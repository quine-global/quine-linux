#!/usr/bin/env bash
# Rebuilds KWin with popup-pointer-focus.patch (README: "Menus you can drag
# through"), as RPMs in /out, for the Containerfile's kwin-builder stage.
# Runs FROM the `updated` stage, as admin-auth/build.sh does: Fedora's own
# source RPM of the version the image ships, built with Fedora's own spec plus
# our patch, and a ".quine" on its release so it replaces Fedora's build. If a
# new KWin moves the code, the patch stops applying and the build says so.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
patch=popup-pointer-focus.patch
# What goes into the image: the binary packages the image already has.
keep=(kwin kwin-common kwin-libs)

dnf install -y --setopt=install_weak_deps=False rpm-build patch
dist="$(rpm -E '%{dist}').quine"
top=$(mktemp -d)
mkdir -p /out

nvr=$(rpm -q --qf '%{VERSION}-%{RELEASE}' kwin)
V=$(rpm -q --qf '%{VERSION}' kwin)
echo "Rebuilding kwin-$nvr with $patch"
cd "$top"
# As taskmanager/build.sh: the source repos only carry each package's newest
# build, and Koji keeps every one.
srpm="kwin-$nvr.src.rpm"
dnf download --source --enablerepo=fedora-source,updates-source "kwin-$nvr" || true
if [ ! -s "$srpm" ]; then
  url="https://kojipkgs.fedoraproject.org/packages/kwin/$V/${nvr#"$V"-}/src/$srpm"
  echo "$srpm isn't in the repos any more; from Koji: $url"
  curl -fsSL --retry 5 -o "$srpm" "$url"
fi
rpm -i --define "_topdir $top" "$srpm"
spec="$top/SPECS/kwin.spec"
cp "$here/$patch" "$top/SOURCES/quine-$patch"
# %autosetup -p1 applies every Patch line; ours goes after Source0.
grep -q '^%autosetup.*-p1' "$spec" || { echo "$spec has no '%autosetup -p1' to apply $patch with" >&2; exit 1; }
sed -i "0,/^Source0:/{/^Source0:/a Patch9001: quine-$patch
}" "$spec"
grep -q "^Patch9001: quine-$patch" "$spec"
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
