#!/usr/bin/env bash
# Rebuilds a Fedora package with the commits of our fork of it, as RPMs in
# /out, for the Containerfile's <package>-builder stages (README: "Packages
# built from our forks"). Runs FROM the `updated` stage: Fedora's own source
# RPM of the version the image ships and Fedora's own spec (rebuild.sh, which
# is xdg-desktop-portal/build.sh, does that part), plus our commits as
# patches: those on the fork's <branch> that <base> lacks, <base> coming from
# our pull mirror of upstream. `{V}` in either is the installed version.
#
#   build.sh <package> <fork> <mirror> <branch> <base>
#   build.sh rpm-ostree rpm-ostree mirror-coreos-rpm-ostree main main
#       our commits on upstream's main, tried on Fedora's release
#   build.sh kwin kwin mirror-kde-kwin 'quine-v{V}' 'v{V}'
#       a branch per KDE release: that release's tag plus our commits
#
# A commit that doesn't apply to Fedora's release (moved code, or upstream
# took the fix) stops the build. FORK_SRC: a checkout of the fork to use
# instead of cloning it (the fork's own CI, testing a push).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
pkg=$1 fork=$2 mirror=$3
forge=${FORGE:-https://forge.in.quineglobal.com/quine-global}

dnf install -y --setopt=install_weak_deps=False git-core
V=$(rpm -q --qf '%{VERSION}' "$pkg")
branch=${4//\{V\}/$V} base=${5//\{V\}/$V}

if [ -n "${FORK_SRC:-}" ]; then
  src=$FORK_SRC
  # Owned by the runner's user, not root; not in git's global config, as
  # $HOME is /root (see CARGO_HOME below).
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0="$src"
else
  src=$(mktemp -d)
  git clone --quiet --filter=blob:none --branch "$branch" "$forge/$fork.git" "$src" ||
    { echo "no branch $branch in quine-global/$fork: make it (our commits on $base) for Fedora's $pkg $V" >&2; exit 1; }
fi
# The base: a branch or a tag of the mirror.
git -C "$src" fetch --quiet --filter=blob:none "$forge/$mirror.git" "$base" 2>/dev/null ||
  git -C "$src" fetch --quiet --filter=blob:none "$forge/$mirror.git" "refs/tags/$base"
echo "$fork $branch: $(git -C "$src" rev-parse --short HEAD); $mirror $base: $(git -C "$src" rev-parse --short FETCH_HEAD); the image has $(rpm -q "$pkg")"

# In a bootc image /root (Cargo's home, git's global config) is a link to
# /var/roothome, which a build container doesn't have.
export CARGO_HOME
CARGO_HOME=$(mktemp -d)

patches=$(mktemp -d)
# Not .forgejo/: the fork's own CI, nothing the package is built from.
git -C "$src" format-patch --quiet -o "$patches" FETCH_HEAD..HEAD -- . ':!.forgejo'
ls "$patches"/*.patch >/dev/null 2>&1 || { echo "$fork $branch has no commits $base lacks" >&2; exit 1; }
ls "$patches"
"$here/rebuild.sh" "$pkg" "$patches"
