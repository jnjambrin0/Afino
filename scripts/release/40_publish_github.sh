#!/usr/bin/env bash
# Stage: publish. Uploads the disk image to the GitHub release of the tag as <app>-<tag>.dmg and
# commits updates/stable/ to the gh-pages branch, which serves the feed. Skipped by release.sh
# when SKIP_PUBLISH=1. Needs gh (signed in, with push access), git and rsync.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/common.sh"

load_release_config
load_release_state

require_cmd gh
require_cmd git
require_cmd rsync

require_var RELEASE_DMG_PATH
require_var RELEASE_APPCAST_PATH
require_var RELEASE_SOURCE_COMMIT
require_var RELEASE_TAG
require_var RELEASE_DMG_SHA256
require_var RELEASE_APPCAST_SHA256
assert_release_checkout "$RELEASE_TAG" "$RELEASE_SOURCE_COMMIT"
[[ "$(upstream_tag_commit "$RELEASE_TAG")" == "$RELEASE_SOURCE_COMMIT" ]] || die "Remote tag differs from the prepared commit."
[[ "${RELEASE_TAG#v}" == "$RELEASE_SHORT_VERSION" ]] || die "Prepared version differs from release tag."

resolve_release_file_path() {
  local requested_path="$1"
  local label="$2"
  local search_root
  local basename_path
  local resolved
  local candidate candidates=()

  if [[ -f "$requested_path" ]]; then
    printf '%s\n' "$requested_path"
    return 0
  fi

  search_root="$REPO_ROOT/updates"
  basename_path="$(basename "$requested_path")"
  # A resumed job may run in a different checkout. macOS Bash lacks mapfile.
  while IFS= read -r -d '' candidate; do
    candidates+=("$candidate")
  done < <(find "$search_root" -type f -name "$basename_path" -print0 2>/dev/null)

  if [[ "${#candidates[@]}" -eq 1 ]]; then
    resolved="${candidates[0]}"
    log "Resolved $label path '$requested_path' to '$resolved'." >&2
    printf '%s\n' "$resolved"
    return 0
  fi

  if [[ "${#candidates[@]}" -gt 1 ]]; then
    printf '[release] ERROR: Ambiguous %s path. Requested: %s\n' "$label" "$requested_path" >&2
    printf '[release] ERROR: Matching candidates under updates/:\n' >&2
    printf '  %s\n' "${candidates[@]}" >&2
    exit 1
  fi

  printf '[release] ERROR: %s file not found: %s\n' "$label" "$requested_path" >&2
  if [[ -d "$search_root" ]]; then
    printf '[release] Available files under updates/:\n' >&2
    find "$search_root" -maxdepth 4 -type f | sort >&2 || true
  fi
  exit 1
}

RELEASE_DMG_PATH="$(resolve_release_file_path "$RELEASE_DMG_PATH" "Release DMG")"
RELEASE_APPCAST_PATH="$(resolve_release_file_path "$RELEASE_APPCAST_PATH" "Release appcast")"

publish_updates_dir="$UPDATES_DIR"
if [[ ! -f "$publish_updates_dir/appcast.xml" ]]; then
  publish_updates_dir="$(dirname "$RELEASE_APPCAST_PATH")"
fi
[[ "$(file_digest "$publish_updates_dir/appcast.xml")" == "$RELEASE_APPCAST_SHA256" ]] || die "Prepared appcast changed."
[[ "$(file_digest "$publish_updates_dir/$APP_NAME-$RELEASE_BUILD_VERSION.dmg")" == "$RELEASE_DMG_SHA256" ]] || die "Prepared update image changed."

timeout_seconds="${PUBLISH_TIMEOUT_SECONDS:-900}"

run_with_timeout() {
  local label="$1"
  shift
  local start_ts cmd_pid elapsed cmd_status
  start_ts="$(date +%s)"
  log "$label: started"

  "$@" &
  cmd_pid="$!"

  while kill -0 "$cmd_pid" >/dev/null 2>&1; do
    elapsed="$(( $(date +%s) - start_ts ))"
    if (( elapsed > timeout_seconds )); then
      log "$label: exceeded timeout (${timeout_seconds}s). Sending SIGTERM."
      kill "$cmd_pid" >/dev/null 2>&1 || true
      sleep 2
      kill -9 "$cmd_pid" >/dev/null 2>&1 || true
      wait "$cmd_pid" 2>/dev/null || true
      die "$label timed out after ${timeout_seconds}s"
    fi
    sleep 1
  done

  set +e
  wait "$cmd_pid"
  cmd_status="$?"
  set -e
  if [[ "$cmd_status" -ne 0 ]]; then
    die "$label failed with exit code $cmd_status"
  fi
  elapsed="$(( $(date +%s) - start_ts ))"
  log "$label: completed in ${elapsed}s"
}

public_dmg_temp_dir=""
pages_checkout=""
cleanup() {
  if [[ -n "${pages_checkout:-}" ]]; then
    rm -rf "$pages_checkout"
  fi
  if [[ -n "${public_dmg_temp_dir:-}" ]]; then
    rm -rf "$public_dmg_temp_dir"
  fi
}
trap cleanup EXIT

list_release_asset_names() {
  gh release view "$release_tag" --repo "$GITHUB_REPOSITORY" --json assets --jq '.assets[].name'
}

cleanup_legacy_numbered_dmg_assets() {
  local asset_name
  local cleaned_count=0

  while IFS= read -r asset_name; do
    [[ -n "$asset_name" ]] || continue
    if is_legacy_numbered_dmg_asset "$asset_name"; then
      run_with_timeout "Delete legacy release asset ($asset_name)" \
        gh release delete-asset "$release_tag" "$asset_name" --repo "$GITHUB_REPOSITORY" --yes
      cleaned_count="$((cleaned_count + 1))"
    fi
  done <<<"$verified_asset_names"

  if [[ "$cleaned_count" -gt 0 ]]; then
    log "Deleted $cleaned_count legacy numbered DMG asset(s) from release $release_tag."
  else
    log "No legacy numbered DMG assets found for release $release_tag."
  fi
}

validate_release_assets() {
  local asset_name
  local has_public_dmg=0
  local legacy_assets=()

  while IFS= read -r asset_name; do
    [[ -n "$asset_name" ]] || continue
    if [[ "$asset_name" == "$public_dmg_name" ]]; then
      has_public_dmg=1
    fi
    if is_legacy_numbered_dmg_asset "$asset_name"; then
      legacy_assets+=("$asset_name")
    fi
  done < <(list_release_asset_names || true)

  [[ "$has_public_dmg" -eq 1 ]] || die "Expected canonical GitHub release DMG asset is missing: $public_dmg_name"
  if [[ "${#legacy_assets[@]}" -gt 0 ]]; then
    printf '[release] ERROR: Legacy numbered DMG assets remain in release %s:\n' "$release_tag" >&2
    printf '  %s\n' "${legacy_assets[@]}" >&2
    die "Canonical release asset validation failed."
  fi
}

release_tag="$RELEASE_TAG"
public_dmg_name="${APP_NAME}-${release_tag}.dmg"
public_dmg_temp_dir="$(mktemp -d "${TMPDIR:-/tmp}/promptimprover-release-assets.XXXXXX")"
public_dmg_path="$public_dmg_temp_dir/$public_dmg_name"
cp "$RELEASE_DMG_PATH" "$public_dmg_path"
[[ "$(file_digest "$public_dmg_path")" == "$RELEASE_DMG_SHA256" ]] || die "Prepared release image changed."

check_release_assets "$public_dmg_temp_dir/existing.dmg"

pages_checkout="$(mktemp -d "${TMPDIR:-/tmp}/promptimprover-pages.XXXXXX")"

# Keep Pages publishing independent of the developer's checkout and index.
git clone --quiet --no-checkout --shared "$REPO_ROOT" "$pages_checkout"
git -C "$pages_checkout" remote set-url origin "$(git -C "$REPO_ROOT" remote get-url origin)"
feed_tree=absent
if git -C "$REPO_ROOT" ls-remote --exit-code --heads origin "$GITHUB_PAGES_BRANCH" >/dev/null 2>&1; then
  run_with_timeout "Fetch GitHub Pages branch" git -C "$REPO_ROOT" fetch origin "$GITHUB_PAGES_BRANCH"
  git -C "$pages_checkout" checkout --detach "$(git -C "$REPO_ROOT" rev-parse "origin/$GITHUB_PAGES_BRANCH")"
  if [[ -d "$pages_checkout/$GITHUB_PAGES_PATH" ]]; then
    feed_tree="$(git -C "$pages_checkout" rev-parse --verify "HEAD:$GITHUB_PAGES_PATH")"
  fi
else
  [[ $? == 2 ]] || die "Cannot query GitHub Pages branch."
  git -C "$pages_checkout" switch --orphan "$GITHUB_PAGES_BRANCH"
fi
assert_feed_base "$feed_tree" "$pages_checkout/$GITHUB_PAGES_PATH" "$publish_updates_dir"

if [[ "$upload_needed" == yes ]]; then
  run_with_timeout "GitHub release asset upload ($public_dmg_name)" \
    gh release upload "$release_tag" "$public_dmg_path" --repo "$GITHUB_REPOSITORY"
else
  log "Already uploaded and byte-identical: $public_dmg_name"
fi
cleanup_legacy_numbered_dmg_assets
validate_release_assets

mkdir -p "$pages_checkout/$GITHUB_PAGES_PATH"
rsync -a --delete "$publish_updates_dir/" "$pages_checkout/$GITHUB_PAGES_PATH/"

if [[ -n "$(git -C "$pages_checkout" status --porcelain)" ]]; then
  # updates/ is ignored in the main branch .gitignore; force-add in Pages checkout.
  git -C "$pages_checkout" add -A -f -- "$GITHUB_PAGES_PATH"
  git -C "$pages_checkout" commit -m "Publish updates for $release_tag"
  run_with_timeout "Push GitHub Pages updates" git -C "$pages_checkout" push origin HEAD:"$GITHUB_PAGES_BRANCH"
else
  log "No GitHub Pages changes to publish."
fi

log "GitHub release asset uploaded and feed artifacts published."
