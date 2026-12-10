#!/usr/bin/env bash
# Builds qtermwidget (the terminal widget qterminal draws with) as RPMs in
# /out: Fedora's own source RPM of its newest qtermwidget for this Fedora
# release, with Fedora's spec plus our patches (qtermwidget/*.patch, from
# quine-global/qtermwidget's branches), release <Fedora's>.quine<N>. Our repo
# has priority, so `dnf install qterminal` on Quine Linux gets this instead
# of Fedora's (README "qtermwidget").
#
# Runs in a registry.fedoraproject.org/fedora:<release> container, for
# .forgejo/workflows/qtermwidget.yml. QUINE_N (required) numbers our
# changes: the count of commits that touched qtermwidget/, so a new patch
# makes a newer release of the same version. With PUBLISHED_URL (our repo,
# https://packages.quineglobal.com/quine-linux/rpm/) it builds nothing, and
# says so, if that release is there already.
# If a new qtermwidget moves the code, the patch stops applying and the
# build says so.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
: "${QUINE_N:?QUINE_N: the count of commits that touched qtermwidget/}"

dnf install -y -q --setopt=install_weak_deps=False rpm-build patch dnf-plugins-core >/dev/null
dist="$(rpm -E '%{dist}').quine$QUINE_N"
top=$(mktemp -d)
mkdir -p /out
cd "$top"

dnf download -q --source qtermwidget
srpm=(qtermwidget-*.src.rpm)
[ "${#srpm[@]}" = 1 ] || { echo "expected one source RPM, got: ${srpm[*]}" >&2; exit 1; }
V=$(rpm -qp --qf '%{VERSION}' "${srpm[0]}")
fedora_release=$(rpm -qp --qf '%{RELEASE}' "${srpm[0]}")
# Fedora's Release is "<n>%{?dist}": ours is the same <n> with our dist.
ours="$V-${fedora_release%"$(rpm -E '%{dist}')"}$dist"
echo "Fedora's qtermwidget-$V-$fedora_release; ours: qtermwidget-$ours"

if [ -n "${PUBLISHED_URL:-}" ] &&
   dnf -q repoquery --repofrompath=published,"$PUBLISHED_URL" --repo published \
     --setopt=published.gpgcheck=0 --setopt=published.username=quine \
     --setopt=published.password=linux --qf '%{version}-%{release}\n' qtermwidget 2>/dev/null |
   grep -qx "$ours"; then
  echo "qtermwidget-$ours is published already: nothing to build"
  exit 0
fi

rpm -i --define "_topdir $top" "${srpm[0]}"
spec="$top/SPECS/qtermwidget.spec"
grep -q '^%autosetup.*-p1' "$spec" || { echo "$spec has no '%autosetup -p1' to apply our patches with" >&2; exit 1; }
n=9001
for p in "$here"/*.patch; do
  name="quine-$(basename "$p")"
  cp "$p" "$top/SOURCES/$name"
  # %autosetup -p1 applies every Patch line; ours go after Source0.
  sed -i "0,/^Source0:/{/^Source0:/a Patch$n: $name
}" "$spec"
  grep -q "^Patch$n: $name" "$spec"
  n=$((n + 1))
done
dnf builddep -y -q --setopt=install_weak_deps=False "$spec" >/dev/null
rpmbuild -bb --define "_topdir $top" --define "dist $dist" \
  --define 'debug_package %{nil}' "$spec"
find "$top/RPMS" -name '*.rpm' ! -name '*-debug*' -exec cp -v {} /out/ \;

# The library, and newer than Fedora's build of the same version.
f=(/out/qtermwidget-"$V"-*.rpm)
[ "${#f[@]}" = 1 ] && [ -s "${f[0]}" ] || { echo "expected one qtermwidget RPM in /out, got: ${f[*]}" >&2; exit 1; }
files=$(rpm -qlp "${f[0]}")
grep -q '/libqtermwidget6\.so\.' <<<"$files" || { echo "${f[0]} has no libqtermwidget6" >&2; exit 1; }
rpm --eval "%{lua: print(rpm.vercmp('$ours', '$V-$fedora_release'))}" | grep -qx 1 ||
  { echo "$ours isn't newer than Fedora's $V-$fedora_release" >&2; exit 1; }
ls -l /out
