#!/usr/bin/env bash
# Builds System Settings (the app, /usr/bin/systemsettings) from our fork,
# quine-global/systemsettings, branch quine-v<installed plasma-systemsettings
# version>, into /out, for the Containerfile's systemsettings-builder (FROM
# `updated`). Our commit there keeps the sidebar's two columns open however
# narrow the window (README, "System Settings' sidebar"). Its QML is compiled
# into the binary, so the binary is all the image takes.
#
# The -devel packages are pinned to the installed versions (older ones come
# from Fedora's updates-archive), like kickoff/build.sh's.
set -euo pipefail

v() { rpm -q --qf '%{VERSION}-%{RELEASE}' "$1"; }
devel=(cmake gcc-c++ extra-cmake-modules redhat-rpm-config
  "qt6-qtbase-devel-$(v qt6-qtbase)"
  "qt6-qtdeclarative-devel-$(v qt6-qtdeclarative)"
  "plasma-activities-devel-$(v plasma-activities)")
# kf6-kio is split (kf6-kio-core, -gui, ...): pin to whichever is there.
for f in kauth kcrash kitemviews kitemmodels kcmutils ki18n kio kservice \
         kiconthemes kwidgetsaddons kwindowsystem kxmlgui kdbusaddons kconfig \
         kguiaddons kirigami kjobwidgets krunner kcolorscheme; do
  for pkg in "kf6-$f" "kf6-$f-core"; do
    if rpm -q "$pkg" >/dev/null 2>&1; then devel+=("kf6-$f-devel-$(v "$pkg")"); break; fi
  done
done
dnf install -y --setopt=install_weak_deps=False \
  --enablerepo=updates-archive "${devel[@]}"

work=$(mktemp -d)
V=$(rpm -q --qf '%{VERSION}' plasma-systemsettings)
echo "Building System Settings from quine-global/systemsettings, branch quine-v$V"
curl -fsSL --retry 3 -o "$work/systemsettings.tar.gz" \
  "https://forge.in.quineglobal.com/quine-global/systemsettings/archive/quine-v$V.tar.gz" ||
  { echo "No branch quine-v$V in quine-global/systemsettings: the image moved to Plasma $V. Make it: KDE's tag v$V plus our commits from the newest quine-v* branch there" >&2; exit 1; }
tar -xzf "$work/systemsettings.tar.gz" -C "$work"

# Fedora's own flags (hardening, --as-needed), as its package builds use.
export CFLAGS=$(rpm -E '%{build_cflags}') CXXFLAGS=$(rpm -E '%{build_cxxflags}') LDFLAGS=$(rpm -E '%{build_ldflags}')
cmake -S "$work/systemsettings" -B "$work/build" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX=/usr -DBUILD_TESTING=OFF
cmake --build "$work/build" -j"$(nproc)" --target systemsettings
install -Dm755 -s "$work/build/bin/systemsettings" /out/usr/bin/systemsettings
ls -l /out/usr/bin/systemsettings
