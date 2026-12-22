#!/usr/bin/env bash
# prune-releases.sh [KEEP]: keeps the downloads of the newest KEEP releases
# (default 2) and deletes the rest: <bucket>/releases/<tag>/ in MinIO, and
# the release page's links to them. The release pages stay.
#
# Each release's files are about 28 GB, on the forge's data disk on the Mac
# mini; four releases in a day filled it and the forge went read-only
# (2026-12-21).
#
# Newest by the release's date, not the version: the same order as the
# releases page. The release being made ($GITHUB_REF_NAME) is always kept.
# DRY_RUN=1 says what it would delete and deletes nothing.
#
# Needs: GITHUB_SERVER_URL, GITHUB_REPOSITORY, TOKEN (write to releases),
# MINIO_ENDPOINT, MINIO_BUCKET, and rclone's `store:` remote (iso.yml's env).
set -euo pipefail

keep=${1:-2}
dry=${DRY_RUN:-}
api="$GITHUB_SERVER_URL/api/v1/repos/$GITHUB_REPOSITORY/releases"
auth=(-H "Authorization: token $TOKEN")
files_url="${MINIO_ENDPOINT}/${MINIO_BUCKET}/releases/"

# Every release, newest first (the API's order), past the first page too.
releases=$(mktemp)
trap 'rm -f "$releases"' EXIT
page=1
while :; do
  batch=$(curl -fsS "${auth[@]}" "$api?limit=50&page=$page")
  [ "$(jq length <<<"$batch")" -gt 0 ] || break
  jq -c '.[]' <<<"$batch" >>"$releases"
  page=$((page + 1))
done

mapfile -t kept < <(jq -r 'select(.draft | not) | .tag_name' "$releases" | head -n "$keep")
[ -z "${GITHUB_REF_NAME:-}" ] || kept+=("$GITHUB_REF_NAME")
echo "keeping: ${kept[*]}"
is_kept() { local t; for t in "${kept[@]}"; do [ "$t" = "$1" ] && return 0; done; return 1; }

# The files: every releases/<tag>/ in the bucket that isn't kept.
for dir in $(rclone lsf --dirs-only "store:${MINIO_BUCKET}/releases/"); do
  tag=${dir%/}
  is_kept "$tag" && continue
  echo "deleting the files of $tag"
  [ -n "$dry" ] || rclone purge "store:${MINIO_BUCKET}/releases/$tag"
done

# The links: a release that isn't kept loses its links to those files.
while read -r rel; do
  tag=$(jq -r .tag_name <<<"$rel")
  is_kept "$tag" && continue
  id=$(jq -r .id <<<"$rel")
  assets=$(jq -r --arg u "$files_url" '.assets[] | select(.browser_download_url | startswith($u)) | .id' <<<"$rel")
  [ -n "$assets" ] || continue
  echo "unlinking the files of $tag"
  [ -z "$dry" ] || continue
  for a in $assets; do
    curl -fsS -X DELETE "${auth[@]}" "$api/$id/assets/$a" >/dev/null
  done
done <"$releases"
