#!/usr/bin/env bash
# Rebuilds xdg-desktop-portal with the patches next to this file (README:
# "The Trash portal"), as RPMs in /out, for the Containerfile's
# xdg-desktop-portal-builder stage. Runs FROM the `updated` stage, as
# kwin/build.sh does: Fedora's own source RPM of the version the image ships,
# built with Fedora's own spec plus our patches, and a ".quine" on its release
# so it replaces Fedora's build. If a new version moves the code, a patch
# stops applying and the build says so.
#
# The patches (git format-patch, against upstream's 1.22.1 tag):
# - 0001: upstream's "trash: Allow trash directories to have any mode"
#   (flatpak/xdg-desktop-portal#2088, on main, not in a release yet): a trash
#   folder that isn't 0700 made every sandboxed app's trashing fail.
# - 0002: ours: a failed TrashFile returns a D-Bus error saying why, instead
#   of a bare 0, so apps can show the reason.
# Drop 0001 once Fedora ships a release with it.
#
# Another package, the same way: build.sh <package> <patch dir>
# (kde-gtk-config-builder in the Containerfile). A `files` file in the
# patch dir lists what the patches add, for the spec's first %files.
set -euo pipefail
pkg=${1:-xdg-desktop-portal}
here=${2:-$(cd "$(dirname "$0")" && pwd)}

dnf install -y --setopt=install_weak_deps=False rpm-build patch
dist="$(rpm -E '%{dist}').quine"
top=$(mktemp -d)
mkdir -p /out

nvr=$(rpm -q --qf '%{VERSION}-%{RELEASE}' "$pkg")
V=$(rpm -q --qf '%{VERSION}' "$pkg")
cd "$top"
# As kwin/build.sh: the source repos only carry each package's newest build,
# and Koji keeps every one.
srpm="$pkg-$nvr.src.rpm"
# What goes into the image: the binary packages the image already has from it.
mapfile -t keep < <(rpm -qa --qf '%{NAME} %{SOURCERPM}\n' | awk -v s="$srpm" '$2 == s { print $1 }')
[ "${#keep[@]}" -gt 0 ] || { echo "nothing installed comes from $srpm" >&2; exit 1; }
dnf download --source --enablerepo=fedora-source,updates-source "$pkg-$nvr" || true
if [ ! -s "$srpm" ]; then
  url="https://kojipkgs.fedoraproject.org/packages/$pkg/$V/${nvr#"$V"-}/src/$srpm"
  echo "$srpm isn't in the repos any more; from Koji: $url"
  curl -fsSL --retry 5 -o "$srpm" "$url"
fi
rpm -i --define "_topdir $top" "$srpm"
spec="$top/SPECS/$pkg.spec"

# %autosetup -p1 applies every Patch line; ours go after Source0, in order.
grep -q '^%autosetup.*-p1' "$spec" || { echo "$spec has no '%autosetup -p1' to apply our patches with" >&2; exit 1; }
n=9001
lines=""
for p in "$here"/*.patch; do
  b=$(basename "$p")
  echo "Rebuilding $pkg-$nvr with $b"
  cp "$p" "$top/SOURCES/quine-$b"
  lines+="Patch$n: quine-$b\n"
  n=$((n + 1))
done
sed -i "0,/^Source0:/{/^Source0:/a $lines
}" "$spec"
grep -c '^Patch90[0-9][0-9]: quine-' "$spec" | grep -qx "$(ls "$here"/*.patch | wc -l)"

if [ -f "$here/files" ]; then
  grep -q '^%files' "$spec"
  sed -i "0,/^%files/{/^%files/r $here/files
}" "$spec"
fi

dnf builddep -y --setopt=install_weak_deps=False "$spec"
rpmbuild -bb --define "_topdir $top" --define "dist $dist" \
  --define 'debug_package %{nil}' "$spec"
for k in "${keep[@]}"; do
  find "$top/RPMS" -name "$k-$V-*.rpm" -exec cp -v {} /out/ \;
done

# One of each, and each newer than the one it replaces.
for k in "${keep[@]}"; do
  f=(/out/"$k"-[0-9]*.rpm)
  [ "${#f[@]}" = 1 ] && [ -s "${f[0]}" ] || { echo "expected one $k RPM in /out, got: ${f[*]}" >&2; exit 1; }
  new=$(rpm -qp --qf '%{EPOCH}:%{VERSION}-%{RELEASE}' "${f[0]}" | sed 's/^(none)/0/')
  old=$(rpm -q --qf '%{EPOCH}:%{VERSION}-%{RELEASE}' "$k" | sed 's/^(none)/0/')
  rpm --eval "%{lua: print(rpm.vercmp('$new', '$old'))}" | grep -qx 1 \
    || { echo "$k: $new isn't newer than the installed $old" >&2; exit 1; }
done
ls -l /out
