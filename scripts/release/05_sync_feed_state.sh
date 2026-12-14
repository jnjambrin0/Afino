#!/usr/bin/env bash
# Stage: sync the feed. Mirrors the published feed (updates/stable on the gh-pages branch) into the
# local updates/stable/, so the build number and the appcast start from what is live. Without a
# gh-pages branch it starts an empty feed. Needs git and rsync.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/common.sh"

load_release_config

require_cmd git
require_cmd rsync

mkdir -p "$UPDATES_DIR"

set +e
git -C "$REPO_ROOT" ls-remote --exit-code --heads origin "$GITHUB_PAGES_BRANCH" >/dev/null 2>&1
ls_remote_status="$?"
set -e

if [[ "$ls_remote_status" -eq 2 ]]; then
  write_release_state RELEASE_FEED_TREE absent
  log "GitHub Pages branch '$GITHUB_PAGES_BRANCH' not found. Continuing in bootstrap mode."
  exit 0
fi
if [[ "$ls_remote_status" -ne 0 ]]; then
  die "Failed to query origin/$GITHUB_PAGES_BRANCH (ls-remote exit code $ls_remote_status)."
fi

log "Synchronizing existing feed state from origin/$GITHUB_PAGES_BRANCH:$GITHUB_PAGES_PATH"
git -C "$REPO_ROOT" fetch origin "$GITHUB_PAGES_BRANCH"

# Read the exact remote tree without checking out or moving any branch.
snapshot="$(mktemp -d "${TMPDIR:-/tmp}/promptimprover-sync-pages.XXXXXX")"
trap 'rm -rf "$snapshot"' EXIT
if feed_tree="$(git -C "$REPO_ROOT" rev-parse --verify "origin/$GITHUB_PAGES_BRANCH:$GITHUB_PAGES_PATH" 2>/dev/null)"; then
  git -C "$REPO_ROOT" archive "$feed_tree" | tar -xf - -C "$snapshot"
  source_dir="$snapshot"
  rsync -a --delete "$source_dir/" "$UPDATES_DIR/"
  write_release_state RELEASE_FEED_TREE "$feed_tree"
  log "Feed state synchronized into $UPDATES_DIR"
else
  write_release_state RELEASE_FEED_TREE absent
  log "Pages branch exists but '$GITHUB_PAGES_PATH' is missing. Continuing with empty local updates directory."
fi
