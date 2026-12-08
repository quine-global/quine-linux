#!/usr/bin/env bash
# Builds Kickoff (the start menu) from our plasma-desktop fork, into /out, on
# an image with the Plasma it's for installed. Two callers, so both build it
# the same way:
#
# - The Containerfile's kickoff-builder, FROM `updated`, with no argument:
#   fetches branch quine-v<installed plasma-desktop version> from
#   quine-global/plasma-desktop.
# - The fork's own CI (its .dagger/), on our published image, with the
#   applets/kickoff/ directory of the commit under test as the argument. A
#   commit that doesn't build fails there, before this image's build.
#
# The -devel packages are pinned to the installed versions (older ones come
# from Fedora's updates-archive), so the applet can't drift from the Plasma it
# goes into. CMakeLists.txt, next to this file, builds the applet outside
# plasma-desktop's tree.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)

v() { rpm -q --qf '%{VERSION}-%{RELEASE}' "$1"; }
devel=(cmake gcc-c++ extra-cmake-modules
  "libplasma-devel-$(v libplasma)"
  "qt6-qtbase-devel-$(v qt6-qtbase)"
  "qt6-qtdeclarative-devel-$(v qt6-qtdeclarative)")
for f in kcoreaddons kconfig kpackage kwindowsystem kservice ki18n kguiaddons knotifications; do
  devel+=("kf6-$f-devel-$(v "kf6-$f")")
done
dnf install -y --setopt=install_weak_deps=False "${devel[@]}"

work=$(mktemp -d)
V=$(rpm -q --qf '%{VERSION}' plasma-desktop)
if [ $# -ge 1 ]; then
  echo "Building Kickoff from $1, against Plasma $V"
  cp -r "$1" "$work/kickoff"
else
  echo "Building Kickoff from quine-global/plasma-desktop, branch quine-v$V"
  curl -fsSL --retry 3 -o "$work/plasma-desktop.tar.gz" \
    "https://forge.in.quineglobal.com/quine-global/plasma-desktop/archive/quine-v$V.tar.gz" ||
    { echo "No branch quine-v$V in quine-global/plasma-desktop: the image moved to Plasma $V; its rebase workflow makes the branch, or failed to (check its Actions)" >&2; exit 1; }
  tar -xzf "$work/plasma-desktop.tar.gz" -C "$work" --strip-components=2 \
    plasma-desktop/applets/kickoff
fi
cp "$here/CMakeLists.txt" "$work/"

cmake -S "$work" -B "$work/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build "$work/build" -j"$(nproc)"
DESTDIR=/out cmake --install "$work/build" --strip
ls -l /out/usr/lib64/qt6/plugins/plasma/applets/org.kde.plasma.kickoff.so
