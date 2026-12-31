# CLAUDE.md: quine-linux

Quine Linux: a bootc image on our fork of Universal Blue's Aurora (KDE,
Fedora Kinoite underneath), with a live ISO that is also the installer.
[README.md](README.md) explains the build, the overlay and releases;
[GUIDELINES.md](GUIDELINES.md) the build/CI conventions shared with our
other apps. This file is what you'd otherwise rediscover the hard way.

**Positioning:** a general-purpose OS first. Older Intel Macs and PCs Windows
left behind are uses it suits *as well*, never the headline. What may be
claimed about Macs (models, Wi-Fi, keeping files, rollback) is in
[docs/MACS.md](docs/MACS.md); check copy against it.

## Where things are

- **Two repos build the image.** `quine-global/aurora` (the fork,
  published as `forge.in.quineglobal.com/quine-global/aurora:stable`
  and `:stable-arm64`) for changes *inside* Aurora's build; this repo's
  `Containerfile` for everything a `RUN` on top can do. Prefer this repo.
- **Bleeding edge:** the Containerfile's `updated` stage upgrades Aurora to
  Fedora's latest (all but the kernel, which pairs with Universal Blue's
  prebuilt kmods) and rebuilds the initramfs; every other stage builds FROM
  it. Newer than Aurora has tested is fine: fix what breaks. Why, and the
  stable alternative: [docs/UPSTREAM.md](docs/UPSTREAM.md).
- **Published as** `forge.in.quineglobal.com/quine-global/quine-linux`
  (channel, date and commit tags; arm64's end in `-arm64`). Installed
  systems pull `registry.quineglobal.com/quine-linux` (the same image, a
  pull-only name) on one of two channels (README "Channels"): **canary**
  (`canary`, and its old name `latest`, which older installs follow: never
  drop it) gets every build; **production** moves only when someone runs
  Actions → **Promote to production** (`promote.yml`), never by itself or by
  hand. That run also builds production's own ISO and disk image, which the
  website offers by default (`production-media.sh`). Other installs start on
  canary; System Update switches. Release tags
  only make downloads and a Forgejo release.
- **The live ISO** (`live/`): `live/Containerfile` + `build.sh` turn the image
  into a live system; `titanoboa-build-iso.sh` is titanoboa's script with one
  marked change (MokManager in `EFI/BOOT/`). The installer is Anaconda's web
  UI with our **Data disk** step (`live/anaconda-webui/`, built from
  upstream's source at Fedora's version plus `steps.patch`).
- **Kickoff** (the start menu) is rebuilt from our plasma-desktop fork,
  branch `quine-v<Plasma version>`, which the fork's rebase workflow makes
  for each new Plasma. If it hasn't, the build stops and says so. So is
  System Settings' Accessibility page (`access/build.sh`, kcm_access), from
  the same branch.
- **System Settings** (`/usr/bin/systemsettings`) is rebuilt from our
  systemsettings fork, branch `quine-v<version>`, so the sidebar keeps two
  columns (README "System Settings' sidebar"). No rebase workflow there yet:
  a new Plasma stops the build until that branch is made by hand.
- **The start menu's contents** are `menu/`, a directory tree: folders are
  menu folders, files are apps (named as the file, holding the desktop file
  ID). It replaces Plasma's menu entirely (README "The menu tree"); to move,
  rename or hide an app, change the tree, never sed an entry.
- **libtaskmanager** (the task manager's models, in plasma-workspace) is
  rebuilt with `taskmanager/startup-feedback.patch`, so the launch spinner
  follows the app's systemd unit (README "Launch feedback"). `taskmanager/
  build.sh` takes Fedora's source RPM of the installed version; if a new
  Plasma moves the code, the patch stops applying and the build says so.
- **No edit mode:** the shell is locked; System Settings' Taskbar page
  (`taskbar/`, reached by right-clicking the taskbar) moves the taskbar and
  changes its widgets through plasmashell's D-Bus scripting (README "The
  taskbar"). Never the kiosk lock: it blocks those scripts too.
- **Administrator prompts** (polkit-qt6-1, polkit-kde, kio-admin) are Fedora's
  packages rebuilt with `admin-auth/*.patch` (`admin-auth/build.sh`: the
  installed version's source RPM and spec, release `.quine`), so requests
  queue instead of failing while a password dialog is open (README
  "Administrator prompts"). A new version that moves the code stops the build.
- **Packages built from our forks** (KWin, rpm-ostree): Fedora's source RPM
  of the shipped version, plus our fork's commits (`forks/build.sh`, README
  "Packages built from our forks"). Changes go to the fork, not patch files
  here. KWin: quine-global/kwin's `quine-v<version>` branch (KDE's tag plus
  ours: menus you can drag through, with kcminputrc `[PopupPointerFocus]
  OptOut`; popups that close after unlocking; no screenshot crash without a
  GPU), made daily for each new KDE release by the fork's rebase workflow.
  rpm-ostree: quine-global/
  rpm-ostree's `main`, those commits upstream's main lacks (update checks
  with layered packages). Each fork's own CI builds it the same way.
- **xdg-desktop-portal** is Fedora's, rebuilt with
  `xdg-desktop-portal/*.patch` (`xdg-desktop-portal/build.sh`), so
  sandboxed apps can trash files whatever the trash folder's mode, and hear
  why when they can't (README "The Trash portal"). Drop `0001` once Fedora
  ships an xdg-desktop-portal release with upstream's #2088.
- **kde-gtk-config** is Fedora's, rebuilt with `kde-gtk-config/*.patch`
  (upstream master's libadwaita colours, `ColorizeAdwaita`, on in
  `overlay/etc/xdg/kdeglobals`) by `xdg-desktop-portal/build.sh`, so
  Central Package takes Plasma's colours. Drop it once Plasma ships them.
- **Our apps** (layer-wizard, dnf-package-store, swap-watchdog) come from the
  forge's `quine` RPM group, built by each app's own CI; a fix to one reaches
  the image on the next build. KeyMaker, Quple and our forks of Central
  Package (Bazaar), Falkon and Remmina come as Flatpaks from our repo,
  flatpak.quineglobal.com: their CI upload builds, and
  quine-global/flatpak-repo alone publishes them (docs/DISTRIBUTION.md).
- **Our RPM repo** (`repos/quine-linux.repo`, priority 10, signed packages
  only) is on every machine, added last in the Containerfile so the build's
  own dnf installs don't see it. **qtermwidget** with our patches is built
  into it daily by `qtermwidget.yml` (`qtermwidget/build.sh`), not into the
  image, so `dnf install qterminal` gets ours (README "qtermwidget").
- **Python packages for our scripts** (PyGObject, for quine-app-updates):
  uv, from `python/uv.lock`, into a venv at `/usr/lib/quine-linux/python`
  (the Containerfile's `python-builder` stage), not python3-* RPMs. Change
  `python/pyproject.toml`, run `uv lock` there, commit both.
- **How everything is published and updated** (the public hosts, signing
  keys, which app updates how): [docs/DISTRIBUTION.md](docs/DISTRIBUTION.md).
- **Stateful Edition** (planned): a dnf-updated edition built like Fedora's
  KDE Edition, with KIWI; [docs/STATEFUL_EDITION.md](docs/STATEFUL_EDITION.md).
- `installer/` and `output/` are local leftovers, not part of the build.

## CI (`.forgejo/workflows/`)

- `iso.yml`: every push to `main`, every `v*` tag, daily at 07:00 UTC (after any build still running). Builds
  amd64 on `runner-x86-linux` (zeus VM) and arm64 on `runner-arm64-linux`
  (a Tart VM on the Mac mini or on the secondary Mac, whichever is free): image, qcow2, live ISO, uploads to MinIO
  (`s3.quineglobal.com`, bucket `quine-linux`). A build takes ~3 hours,
  arm64 on the secondary Mac ~12 (slow uploads; the limit is 23).
  An empty commit doesn't start one (`paths-ignore` needs a changed file).
  Concurrency is per ref: a push to `main` cancels the running `main` build,
  not a tag build.
- Put `[skip ci]` in a commit that can't change the image (docs, the VM
  test), or it costs a 3-hour build.
- `release.yml` / `beta-release.yml`: tag `main` (README "Releasing"). `vm-test.yml`: boots an
  ISO on zeus's VM 107 ([docs/VM_TEST.md](docs/VM_TEST.md)).
- Build steps run under `retry-on-network-error.sh` (retries on dropped
  fetches and on 30 minutes of silence); base-image pulls have a 60-minute
  limit.

## Gotchas

- **The runners are NixOS:** no `/bin/bash`; scripts use
  `#!/usr/bin/env bash`.
- **No short image names** in Containerfiles: `docker.io/library/node:22`,
  not `node:22`. The runners' podman asks which registry a short name means,
  and in CI nothing answers.
- **Disk space:** podman stages whole images in `/var/tmp`; on the arm64
  runner that's the 54 GB root disk, separate from the 49 GB containers
  disk. Jobs clear builds' leftovers at start and end
  (`.forgejo/clean-runner.sh`); by hand, on both runners: Actions →
  **Clean runners**. A new kind of leftover goes in that script.
- **os-release:** we set `NAME`/`PRETTY_NAME` to Quine Linux but keep
  `ID=aurora` and `VARIANT_ID`: Universal Blue's tooling (ujust, uupd) and
  the Anaconda profile (`os_id`) key on them.
- **The ISO is UEFI-only** (like Aurora's); VMs need OVMF/"Enable EFI".
- **Secure Boot:** the installer queues our MOK for enrollment; the next boot
  of anything with shim must find MokManager beside shim, or it loops.
- **Installed systems update from `registry.quineglobal.com`**, a proxy on
  mainframe (petersweb-infra `edge.nix`), not from the forge name CI pushes
  to. If they ever disagree, machines silently stop updating (2026-11-13 to
  -21: it served a stale copy). `iso.yml`'s "Check the public name serves
  this image" step fails the build when they differ.
- **The forge is tailnet-only** (`forge.in.quineglobal.com`, SSH on 2200).
  MinIO's public name resolves to the forge VM directly on the tailnet; off
  it, it goes through mainframe at Hetzner and is much slower.

## Testing a change

- On a Quine Linux machine: `task test:stage` / `task test:boot`, and
  `task revert` to undo.
- On a VM: Actions → **VM test** (or `task vm`, newest build; `TAG=…` a
  release) puts the build's disk image, installed, on zeus's VM 107 as its
  system disk and waits for its guest agent; `KIND=live` (the workflow's
  `kind`) boots the live ISO, the installer, instead. VM 107 has a second
  100 GB disk with an ext4 partition labelled `data`, for the installer's
  Data disk step. To look at the screen: on zeus,
  `vmvnc 107 capture /tmp/x.png`.

## Pushing

**Always commit and push a requested change** once it's done and checked,
here and in our other repos (quine-update and the rest): don't stop to ask.
Still `[skip ci]` what can't change the image.

Commit, then push to the forge first (`origin`), then GitHub (`gh`): GitHub
is a mirror, and a push that loses the race to it fails with "cannot lock
ref"; check both show the same SHA. A repo with no `gh` remote is
forge-only.
