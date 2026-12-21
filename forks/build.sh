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
#       a branch per KDE release: that release's tag plus our commits. When
#       there's none yet for the image's version, the newest one's commits,
#       applied to the image's version.
#
# A commit that doesn't apply to Fedora's release (moved code, or upstream
# took the fix) stops the build. FORK_SRC: a checkout of the fork to use
# instead of cloning it, and FORK_BRANCH, the branch it's of (the fork's own
# CI).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
pkg=$1 fork=$2 mirror=$3
forge=${FORGE:-https://forge.in.quineglobal.com/quine-global}

dnf install -y --setopt=install_weak_deps=False git-core
V=$(rpm -q --qf '%{VERSION}' "$pkg")
base=${5//\{V\}/$V}
branch=${4//\{V\}/$V}

if [ -n "${FORK_SRC:-}" ]; then
  src=$FORK_SRC
  # Owned by the runner's user, not root; not in git's global config, as
  # $HOME is /root (see CARGO_HOME below).
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0="$src"
  # A branch per version ({V}): the one checked out, or for a pull request
  # the one it's for.
  [ "$4" = "$branch" ] || branch=${FORK_BRANCH:?FORK_SRC with a branch per version needs FORK_BRANCH}
else
  # A branch per version ({V}) that isn't there yet (Fedora moved to a
  # version before the fork's branch was made): the newest one instead.
  if [ "$4" != "$branch" ] && ! git ls-remote --exit-code --heads "$forge/$fork.git" "$branch" >/dev/null; then
    branch=$(git ls-remote --heads "$forge/$fork.git" "${4//\{V\}/*}" | sed 's|.*refs/heads/||' | sort -V | tail -1)
    [ -n "$branch" ] || { echo "quine-global/$fork has no ${4//\{V\}/*} branch" >&2; exit 1; }
  fi
  src=$(mktemp -d)
  git clone --quiet --filter=blob:none --branch "$branch" "$forge/$fork.git" "$src"
fi
fetch() { # a branch or tag of the mirror, as FETCH_HEAD
  git -C "$src" fetch --quiet --filter=blob:none "$forge/$mirror.git" "$1" 2>/dev/null ||
    git -C "$src" fetch --quiet --filter=blob:none "$forge/$mirror.git" "refs/tags/$1"
}
# The branch's own base: for a branch per version, that version's tag.
own=$base
if [ "$4" != "${4//\{V\}/$V}" ]; then
  prefix=${4%%\{V\}*} suffix=${4##*\{V\}}
  v=${branch#"$prefix"} v=${v%"$suffix"}
  own=${5//\{V\}/$v}
fi
fetch "$own"
ownrev=$(git -C "$src" rev-parse FETCH_HEAD)
echo "$fork $branch: $(git -C "$src" rev-parse --short HEAD), on $mirror $own $(git -C "$src" rev-parse --short "$ownrev"); the image has $(rpm -q "$pkg")"

# In a bootc image /root (Cargo's home, git's global config) is a link to
# /var/roothome, which a build container doesn't have.
export CARGO_HOME
CARGO_HOME=$(mktemp -d)

patches=$(mktemp -d)
# Not .forgejo/: the fork's own CI, nothing the package is built from.
ours() { git -C "$src" format-patch --quiet -o "$1" "$2..${3:-HEAD}" -- . ':!.forgejo'; }
ours "$patches" "$ownrev"
if [ "$own" != "$base" ]; then
  # The branch is for another version than the image's: put our commits on
  # the image's version first.
  echo "$branch isn't for $V: applying our commits to $base"
  fetch "$base"
  onto=$(mktemp -d)
  git -C "$src" worktree add --quiet --detach "$onto" FETCH_HEAD
  if ! git -C "$onto" -c user.name="Quine Linux" -c user.email=build@quineglobal.com am -3 --quiet "$patches"/*.patch; then
    git -C "$onto" am --show-current-patch=diff | head -20 >&2 || true
    echo "our commits on $branch don't apply to $base: make ${4//\{V\}/$V} on quine-global/$fork by hand" >&2
    exit 1
  fi
  baserev=$(git -C "$src" rev-parse FETCH_HEAD)
  rm -f "$patches"/*.patch
  git -C "$onto" format-patch --quiet -o "$patches" "$baserev..HEAD"
fi
ls "$patches"/*.patch >/dev/null 2>&1 || { echo "$fork $branch has no commits $own lacks" >&2; exit 1; }
ls "$patches"
"$here/rebuild.sh" "$pkg" "$patches"
