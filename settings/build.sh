#!/usr/bin/env bash
# Builds Quine Linux's System Settings pages (settings/CMakeLists.txt: the
# "Quine Linux" category and its pages) into /out, for the Containerfile's
# settings-builder. Runs FROM the `updated` stage, with the -devel packages
# pinned to the installed versions, like taskbar/build.sh, so the plugins are
# built against the Frameworks they load into.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)

v() { rpm -q --qf '%{VERSION}-%{RELEASE}' "$1"; }

devel=(cmake gcc-c++ extra-cmake-modules redhat-rpm-config
  "qt6-qtbase-devel-$(v qt6-qtbase)"
  "qt6-qtdeclarative-devel-$(v qt6-qtdeclarative)")
# kf6-kio is split (kf6-kio-core, -gui, ...): pin to whichever is there.
for f in kcoreaddons kcmutils; do
  for pkg in "kf6-$f" "kf6-$f-core"; do
    if rpm -q "$pkg" >/dev/null 2>&1; then devel+=("kf6-$f-devel-$(v "$pkg")"); break; fi
  done
done
dnf install -y --setopt=install_weak_deps=False \
  --enablerepo=updates-archive "${devel[@]}"

# Fedora's own flags (hardening, --as-needed), as its package builds use.
export CFLAGS=$(rpm -E '%{build_cflags}') CXXFLAGS=$(rpm -E '%{build_cxxflags}') LDFLAGS=$(rpm -E '%{build_ldflags}')
work=$(mktemp -d)
cmake -S "$here" -B "$work" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build "$work" -j"$(nproc)"
DESTDIR=/out cmake --install "$work" --strip

# Where System Settings looks for them.
ls -l /out/usr/lib64/qt6/plugins/plasma/kcms/systemsettings/kcm_quine_appupdates.so \
      /out/usr/lib64/qt6/plugins/plasma/kcms/systemsettings/kcm_quine_credits.so \
      /out/usr/share/systemsettings/categories/settings-quine.desktop
find /out -type f | sort
