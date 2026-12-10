#!/usr/bin/env bash
# Removes what builds leave behind on a runner: iso.yml runs it at the start
# and the end of each job, and the "Clean runners" workflow (clean-runners.yml)
# runs it by hand on both runners. Safe whenever no build is running, and a
# runner takes one job at a time (petersweb-infra, nixos/forgejo-runner.nix),
# so a job that runs it never races another build. Prints free space before
# and after, and what it removed.
#
# Each line is here because its leftovers once filled a runner's disk:
# - Build containers of failed or cancelled builds (`podman ps --external`):
#   they keep their images, ~11 GB each, out of every prune (run 48).
# - Images: a cancelled run skips the cleanup at its end, and its images,
#   25 GB on arm64, left too little of the 50 GB disk for
#   bootc-image-builder (run 50). The next build pulls its bases again.
# - /var/tmp/container_images_storage*: podman stages a whole image there to
#   commit a build step, and a build killed partway leaves it. On arm64
#   /var/tmp is the 54 GB root disk, not the 49 GB containers disk: 14 GB of
#   leftovers there and the live ISO's commit ran out of space (run 60).
#   Staging on the containers disk instead (TMPDIR) filled that one, which
#   also holds the images (run 61), so the staging stays on /var/tmp.
# - /var/tmp/buildah<digits> (a whole image's blobs each) and unused
#   volumes: on runner-x86-linux a 19 GB buildah dir from a build killed on
#   2026-11-08 and a 9.6 GB volume (bootc-image-builder's store from before
#   BIB_STORE) sat there for weeks, until Fedora's daily growth tipped the
#   amd64 build into "no space left on device" (2026-11-29 to 12-01).
# - /var/tmp/quine-chunkah.*: rechunk.sh's output (a whole image, ~5.5 GB),
#   if a build is killed while it runs.
#
# Kept: buildah's cache mounts (/var/tmp/buildah-cache-*, the dnf cache
# between builds) and the other repos' build caches (/var/cache/quine-*).
set -u

disks() { df -h / /var/tmp /var/lib/containers/storage 2>/dev/null | awk 'NR==1 || !seen[$1]++'; }

echo "== Free space before"
disks

ids=$(podman ps -aq --external)
[ -z "$ids" ] || { echo "== Leftover build containers: $ids"; podman rm -f $ids >/dev/null || true; }

echo "== Images, volumes"
podman image prune -af >/dev/null || true
podman volume prune -f || true

echo "== Temp dirs"
shopt -s nullglob
tmp=(/var/tmp/container_images_storage* /var/tmp/buildah[0-9]* /var/lib/containers/tmp
     /var/tmp/quine-chunkah.*)
if [ ${#tmp[@]} -gt 0 ]; then
  du -sh "${tmp[@]}" 2>/dev/null || true
  rm -rf "${tmp[@]}"
fi

echo "== Free space after"
disks
exit 0
