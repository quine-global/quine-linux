#!/usr/bin/env bash
# Prints the image's version, Quine Linux's own (not Aurora's 45.<date>.<n>,
# which the image inherited until 2026-12-11): what System Update and
# `rpm-ostree status` show. Taskfile.yml's build-image puts it in the
# org.opencontainers.image.version label.
#
#   a release (HEAD is tagged v<x.y.z>)   0.1.9
#   any other build                       0.1.9+20261211.1
#
# where 0.1.9 is the newest release, 20261211 the build's date (UTC) and .1
# its number that day: one more than the version the registry's
# latest<suffix> has, if that's from the same release and day. Every build
# of main reaches every machine, so a build between releases needs a name too.
#
# Usage: image-version.sh [tag-suffix]  (-arm64 for the arm64 image). Needs
# the repo's tags (CI's checkout: fetch-depth 0). Pre-releases (v0.1.7-beta.1)
# don't count as releases here.
set -euo pipefail

suffix=${1:-}
release() { git describe --tags "$@" --match 'v[0-9]*' --exclude 'v*-*' 2>/dev/null; }

if tag=$(release --exact-match HEAD); then
  echo "${tag#v}"
  exit 0
fi
base=$(release --abbrev=0 HEAD || echo v0.0.0)
base=${base#v}
day=$(date -u +%Y%m%d)

# The published image's version, if it's reachable (a build away from the
# network starts at .1).
reg=https://registry.quineglobal.com
published=$(
  tok=$(curl -fsS -m 20 "$reg/v2/token?service=container_registry&scope=repository:quine-linux:pull" |
    sed -n 's/.*"token":"\([^"]*\)".*/\1/p')
  cfg=$(curl -fsS -m 20 -H "Authorization: Bearer $tok" -H "Accept: application/vnd.oci.image.manifest.v1+json" \
    "$reg/v2/quine-linux/manifests/latest$suffix" | grep -o '"config":{[^}]*}' | grep -o 'sha256:[0-9a-f]*')
  curl -fsSL -m 60 -H "Authorization: Bearer $tok" "$reg/v2/quine-linux/blobs/$cfg" |
    grep -o '"org.opencontainers.image.version":"[^"]*"' | cut -d'"' -f4
) || published=

n=1
case "$published" in
  "$base+$day".*) n=$((${published##*.} + 1)) ;;
esac
echo "$base+$day.$n"
