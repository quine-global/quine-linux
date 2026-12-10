#!/usr/bin/env bash
# Rechunks the built image (README "Smaller updates"): chunkah splits it into
# content-based layers, files grouped by the RPM they came from, so a package
# that didn't change lands in a layer with the same digest as the last build,
# and machines don't download it again. Without this, each update downloaded
# 3-3.4 GB of the 5.5 GB image (2026-12-08 to -10): one layer per RUN, new
# every build, plus Aurora's own packing, which lumps 3.4 GB of packages into
# one 1.7 GB layer (it allows 256 layers).
#
# Usage: rechunk.sh IMAGE   (rechunks it in place: IMAGE then names the result)
#        rechunk.sh --image   (prints the chunkah image it uses, for iso.yml
#                              to vendor and pull)
#
# 400 layers: more layers, fewer packages in each, so less to download when
# one of them changes. containers-storage stops at 500, and an image built
# FROM ours needs room for its own.
# chunkah as Aurora's build uses it (quine-global/aurora's Justfile,
# `rechunk`); the version is pinned here, vendored like the other upstream
# images (iso.yml).
set -euo pipefail

chunkah=quay.io/coreos/chunkah:latest@sha256:71e593421c5de7dcc7c8c5c50e98d3bac572055a76f399f61a491d123c20a523
max_layers=${MAX_LAYERS:-400}
[ "${1:-}" != --image ] || { echo "$chunkah"; exit 0; }
image=${1:?usage: rechunk.sh IMAGE, or rechunk.sh --image}

# On /var/tmp (clean-runner.sh removes leftovers: /var/tmp/quine-chunkah.*).
work=$(mktemp -d /var/tmp/quine-chunkah.XXXXXX)
trap 'rm -rf "$work"' EXIT

before=$(podman image inspect --format '{{.Id}}' "$image")
# The image's config (labels, among them containers.bootc and ours) carries
# over from podman inspect.
podman inspect "$image" >"$work/config.json"
mkdir "$work/out"

podman run --rm --mount=type=image,src="$image",target=/chunkah \
  -v "$work/config.json:/chunkah-config.json:ro,Z" \
  -v "$work/out:/run/out:Z" \
  "$chunkah" build \
  --compressed \
  --max-layers "$max_layers" \
  --prune /sysroot/ \
  --prune /run/ \
  --label ostree.commit- --label ostree.final-diffid- \
  --config /chunkah-config.json \
  --output oci:/run/out/chunked

after=$(podman pull -q "oci:$work/out/chunked")
podman tag "$after" "$image"
# The unchunked image, now untagged: its space is needed (arm64's disk).
[ "$before" = "$after" ] || podman rmi "$before" >/dev/null 2>&1 || true

# The same files, labels kept, and the layer count we asked for.
n=$(podman image inspect --format '{{len .RootFS.Layers}}' "$image")
label=$(podman image inspect --format '{{index .Labels "containers.bootc"}}' "$image")
echo "$image: rechunked into $n layers"
[ "$label" = 1 ] || { echo "rechunk.sh: the containers.bootc label didn't carry over" >&2; exit 1; }
[ "$n" -le "$max_layers" ] || { echo "rechunk.sh: $n layers, more than $max_layers" >&2; exit 1; }
