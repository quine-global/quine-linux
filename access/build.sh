#!/usr/bin/env bash
# Builds System Settings' Accessibility page (kcm_access) from our
# plasma-desktop fork, into /out, for the Containerfile's access-builder
# (FROM `updated`): the fork's branch quine-v<installed plasma-desktop
# version>, the same branch kickoff/build.sh builds Kickoff from. Our commit
# there lets the Zoom/Magnifier zoom factor take a decimal point.
#
# The -devel packages are pinned to the installed versions (older ones come
# from Fedora's updates-archive), so the page can't drift from the Plasma and
# Frameworks it loads into. CMakeLists.txt, next to this file, builds it
# outside plasma-desktop's tree.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)

v() { rpm -q --qf '%{VERSION}-%{RELEASE}' "$1"; }
devel=(cmake gcc-c++ extra-cmake-modules redhat-rpm-config
  "qt6-qtbase-devel-$(v qt6-qtbase)"
  "qt6-qtbase-private-devel-$(v qt6-qtbase)"
  "qt6-qtdeclarative-devel-$(v qt6-qtdeclarative)")
for f in kconfig kcoreaddons kglobalaccel kguiaddons ki18n kcmutils knotifyconfig kxmlgui; do
  devel+=("kf6-$f-devel-$(v "kf6-$f")")
done
dnf install -y --setopt=install_weak_deps=False \
  --enablerepo=updates-archive "${devel[@]}"

work=$(mktemp -d)
V=$(rpm -q --qf '%{VERSION}' plasma-desktop)
echo "Building kcm_access from quine-global/plasma-desktop, branch quine-v$V"
curl -fsSL --retry 3 -o "$work/plasma-desktop.tar.gz" \
  "https://forge.in.quineglobal.com/quine-global/plasma-desktop/archive/quine-v$V.tar.gz" ||
  { echo "No branch quine-v$V in quine-global/plasma-desktop: the image moved to Plasma $V; its rebase workflow makes the branch, or failed to (check its Actions)" >&2; exit 1; }
tar -xzf "$work/plasma-desktop.tar.gz" -C "$work" --strip-components=2 \
  plasma-desktop/kcms/access
cp "$here/CMakeLists.txt" "$work/"

# Fedora's own flags (hardening, --as-needed), as its package builds use.
export CFLAGS=$(rpm -E '%{build_cflags}') CXXFLAGS=$(rpm -E '%{build_cxxflags}') LDFLAGS=$(rpm -E '%{build_ldflags}')
cmake -S "$work" -B "$work/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build "$work/build" -j"$(nproc)"
DESTDIR=/out cmake --install "$work/build" --strip
ls -l /out/usr/lib64/qt6/plugins/plasma/kcms/systemsettings/kcm_access.so
