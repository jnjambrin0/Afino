#!/usr/bin/env bash
# Offline. No commits, Keychain, signing, network or publication.
set -euo pipefail
source "$(cd "$(dirname "$0")/.." && pwd)/common.sh"
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
export RELEASE_CONFIG_FILE="$temp/config" RELEASE_STATE_FILE="$temp/state"
export UPDATES_DIR="$temp/updates"
mkdir "$UPDATES_DIR"
: >"$RELEASE_CONFIG_FILE"
export RELEASE_TAG=v1.0.3
export FAKE_HEAD=abc FAKE_TAG=abc FAKE_REMOTE=abc FAKE_STATUS=""

cat >"$temp/git" <<'GIT'
#!/usr/bin/env bash
[[ "$1" != -C ]] || shift 2
case "$1" in
  status) printf '%s' "$FAKE_STATUS" ;;
  rev-parse)
    if [[ "$*" == *HEAD* ]]; then echo "$FAKE_HEAD"
    else [[ -n "$FAKE_TAG" ]] || exit 1; echo "$FAKE_TAG"; fi ;;
  ls-remote)
    printf 'tag-object\trefs/tags/%s\n%s\trefs/tags/%s^{}\n' "$RELEASE_TAG" "$FAKE_REMOTE" "$RELEASE_TAG" ;;
  *) exit 99 ;;
esac
GIT
chmod +x "$temp/git"
export PATH="$temp:$PATH"

blocked() {
  if ( "$@" ) >"$temp/log" 2>&1; then
    echo "Expected a refusal from $*" >&2
    exit 1
  fi
  grep -q 'ERROR:' "$temp/log" || { cat "$temp/log"; exit 1; }
}

resolve="$SCRIPT_DIR/06_resolve_release_versions.sh"
FAKE_STATUS='?? unexpected.swift' blocked "$resolve"
FAKE_STATUS=' M tracked.swift' blocked "$resolve"
FAKE_TAG=other blocked "$resolve"
FAKE_TAG='' FAKE_REMOTE=other blocked "$resolve"
echo '<rss><channel><item><enclosure version="9" shortVersionString="1.0.3"/></item></channel></rss>' >"$UPDATES_DIR/appcast.xml"
blocked "$resolve"
echo '<rss><channel><item><version>9</version><shortVersionString>1.0.2</shortVersionString></item></channel></rss>' >"$UPDATES_DIR/appcast.xml"
FAKE_TAG='' "$resolve" # detached CI checkout, annotated tag only available upstream
load_release_state
[[ "$RELEASE_BUILD_VERSION_OVERRIDE" = 10 && "$RELEASE_SOURCE_COMMIT" = abc ]]
FAKE_HEAD=new FAKE_TAG=new blocked assert_release_checkout "$RELEASE_TAG" "$RELEASE_SOURCE_COMMIT"
RELEASE_TAG=v1.0.4 blocked load_release_state

APP_NAME=Afino GITHUB_REPOSITORY=example/Afino
release_tag="$RELEASE_TAG"
public_dmg_name="Afino-$release_tag.dmg"
public_dmg_path="$temp/$public_dmg_name"
printf 'candidate' >"$public_dmg_path"
digest="$(file_digest "$public_dmg_path")"
[[ ${#digest} == 64 ]]
gh() {
  case "$1 $2" in
    'release view') [[ "$assets" != error ]] || return 1; printf '%s' "$assets" ;;
    'release download') cat "$temp/server" ;;
    *) exit 99 ;;
  esac
}
assets=""
check_release_assets "$temp/remote.dmg"
[[ "$upload_needed" = yes ]]
assets="$public_dmg_name"
cp "$public_dmg_path" "$temp/server"
check_release_assets "$temp/remote.dmg"
[[ "$upload_needed" = no ]]
printf 'different' >"$temp/server"
[[ "$(file_digest "$temp/server")" != "$digest" ]]
blocked check_release_assets "$temp/remote.dmg"
assets=Afino-10.dmg blocked check_release_assets "$temp/remote.dmg"
assets=error blocked check_release_assets "$temp/remote.dmg"

mkdir "$temp/live"
cp "$UPDATES_DIR/appcast.xml" "$temp/live/appcast.xml"
cp "$public_dmg_path" "$UPDATES_DIR/Afino-10.dmg"
RELEASE_FEED_TREE=base
assert_feed_base base "$temp/live" "$UPDATES_DIR"
blocked assert_feed_base newer "$temp/live" "$UPDATES_DIR"
cp "$public_dmg_path" "$temp/live/Afino-10.dmg"
assert_feed_base already-pushed "$temp/live" "$UPDATES_DIR"
printf 'different' >"$temp/live/Afino-10.dmg"
blocked assert_feed_base newer "$temp/live" "$UPDATES_DIR"
echo "Release guards OK"
