#!/usr/bin/env bash
# Builds production's downloads for one architecture: the live ISO and disk
# image of the image `production` names (promote.yml, after it promoted), and
# puts them where the website finds them. They differ from a canary build's
# in what they install following: production, not canary.
#
# In the public <bucket>/releases/production/:
#   quine-linux-<version>-production-live-<arch>.iso, ...-<arch>.qcow2
#   SHA256SUMS.<arch>
#   <arch>.json   what linux.quineglobal.com's download page reads; written
#                 last, so it never names a file that isn't there
# Only the current ones are kept (petersweb-infra's pruner leaves this folder
# alone). Does nothing if they're already production's, so running Promote
# again for the same build makes them only if they're missing.
#
# Run from a full checkout (the promoted commit's live/ and disk/ are taken
# from it), logged in to the registry, as root. Env: IMAGE, UPDATE_IMAGE
# (…:production), SUFFIX (the tags' -arm64), ARCH (x86_64 |
# aarch64), ARCH_VARS, MINIO_BUCKET, MINIO_ENDPOINT, rclone's remote `store:`.
set -euo pipefail
: "${IMAGE:?}" "${UPDATE_IMAGE:?}" "${ARCH:?}" "${ARCH_VARS:?}" "${MINIO_BUCKET:?}" "${MINIO_ENDPOINT:?}"
SUFFIX=${SUFFIX:-}
source="$IMAGE:production$SUFFIX"
dir="store:$MINIO_BUCKET/releases/production"
public="$MINIO_ENDPOINT/$MINIO_BUCKET/releases/production"
retry=.forgejo/retry-on-network-error.sh

inspect() { skopeo --registries-conf /dev/null inspect --retry-times 5 "$@" "docker://$source"; }
digest=$(inspect --format '{{.Digest}}') || { echo "::error::can't read $source: promote a build for $ARCH first"; exit 1; }
labels=$(inspect --format '{{json .Labels}}')
created=$(inspect --format '{{.Created.UTC.Format "2006-01-02T15:04:05Z"}}')
version=$(jq -er '."org.opencontainers.image.version"' <<<"$labels")
revision=$(jq -er '."org.opencontainers.image.revision"' <<<"$labels")
echo "== $source is $version, commit ${revision::12}, $digest"

have=$(rclone cat "$dir/$ARCH.json" 2>/dev/null | jq -r .digest 2>/dev/null || true)
if [ "$have" = "$digest" ]; then
  echo "== its downloads are already there: $public/$ARCH.json"
  exit 0
fi

# The installer and disk layout this image was built and tested with.
git checkout -q "$revision" -- live disk

"$retry" podman pull --retry 5 "$source"
podman tag "$source" localhost/quine-linux
# shellcheck disable=SC2086 # ARCH_VARS is several arguments
"$retry" task disk-image CONTAINER_RUNTIME=podman UPDATE_IMAGE="$UPDATE_IMAGE" $ARCH_VARS
# shellcheck disable=SC2086
"$retry" task live-iso CONTAINER_RUNTIME=podman UPDATE_IMAGE="$UPDATE_IMAGE" PAYLOAD_PULL="$source" $ARCH_VARS

# The ISO pulls the image by its tag: if production moved meanwhile, it may
# hold the newer one. That promotion's own run makes its downloads.
now=$(inspect --format '{{.Digest}}')
[ "$now" = "$digest" ] || { echo "::error::production moved to $now during the build: its own run, or this one again, makes its downloads"; exit 1; }

# No + (a space in some URLs) and no .fc45: 0.1.21+20261229.2.fc45 is
# quine-linux-0.1.21-20261229.2-production-...
name="quine-linux-$(sed -E 's/\.fc[0-9]+$//; s/\+/-/g' <<<"$version")-production"
iso="$name-live-$ARCH.iso" disk="$name-$ARCH.qcow2"
rm -rf release && mkdir release
ln output/live/Quine-Linux-Live.iso "release/$iso"
ln output/qcow2/disk.qcow2 "release/$disk"
(cd release && sha256sum -- "$iso" "$disk" >"SHA256SUMS.$ARCH" && cat "SHA256SUMS.$ARCH")
file() { jq -n --arg name "$1" --arg url "$public/$1" --argjson size "$(stat -c %s "release/$1")" '$ARGS.named'; }
jq -n --arg version "$version" --arg commit "$revision" --arg digest "$digest" \
  --arg built "$created" --arg checksums "$public/SHA256SUMS.$ARCH" \
  --argjson iso "$(file "$iso")" --argjson qcow2 "$(file "$disk")" '$ARGS.named' >"$ARCH.json"

rclone copy release/ "$dir/"
rclone copyto --header-upload 'Cache-Control: no-cache' "$ARCH.json" "$dir/$ARCH.json"
cat "$ARCH.json"

# What the last promotion left.
rclone lsf --files-only --include "*-$ARCH.iso" --include "*-$ARCH.qcow2" "$dir/" |
  while IFS= read -r f; do
    case $f in "$iso" | "$disk") continue ;; esac
    echo "== removing $f"
    rclone deletefile "$dir/$f"
  done
echo "Production's $ARCH downloads are $version's: $public/$ARCH.json"
