#!/usr/bin/env bash
# Rebuilds rpm-ostree from our fork (README: "Update checks with layered
# packages"), as RPMs in /out, for the Containerfile's rpm-ostree-builder
# stage. Runs FROM the `updated` stage: Fedora's own source RPM of the
# version the image ships and Fedora's own spec (xdg-desktop-portal/build.sh
# does that part), plus our commits as patches: those on the fork's main
# (forge.in.quineglobal.com/quine-global/rpm-ostree) that upstream's main
# doesn't have.
#
# They're made against upstream main, not the release Fedora ships; if one
# doesn't apply to that release (moved code, or upstream took the fix), the
# build stops here.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=${RPM_OSTREE_REPO:-https://forge.in.quineglobal.com/quine-global/rpm-ostree.git}
# Upstream, from our pull mirror of github.com/coreos/rpm-ostree.
upstream=${RPM_OSTREE_UPSTREAM:-https://forge.in.quineglobal.com/quine-global/mirror-coreos-rpm-ostree.git}

dnf install -y --setopt=install_weak_deps=False git-core
# RPM_OSTREE_SRC: a checkout of the fork to use instead (the fork's own CI,
# .forgejo/workflows/build.yml there, testing a push or pull request).
if [ -n "${RPM_OSTREE_SRC:-}" ]; then
  src=$RPM_OSTREE_SRC
  # Owned by the runner's user, not root; not in git's global config, as
  # $HOME is /root (see CARGO_HOME below).
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0="$src"
else
  src=$(mktemp -d)
  git clone --quiet --filter=blob:none --branch main "$repo" "$src"
fi
git -C "$src" fetch --quiet --filter=blob:none "$upstream" main
echo "${RPM_OSTREE_SRC:-$repo main}: $(git -C "$src" rev-parse --short HEAD); upstream main: $(git -C "$src" rev-parse --short FETCH_HEAD); the image has $(rpm -q rpm-ostree)"

# Cargo's home would be /root/.cargo, and in a bootc image /root is a link to
# /var/roothome, which a build container doesn't have.
export CARGO_HOME
CARGO_HOME=$(mktemp -d)

patches=$(mktemp -d)
# Not .forgejo/: the fork's own CI, nothing rpm-ostree is built from.
git -C "$src" format-patch --quiet -o "$patches" FETCH_HEAD..HEAD -- . ':!.forgejo'
ls "$patches"/*.patch >/dev/null 2>&1 || { echo "the fork's main has no commits upstream's lacks" >&2; exit 1; }
ls "$patches"
"$here/rebuild.sh" rpm-ostree "$patches"
