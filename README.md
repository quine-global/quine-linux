# Quine Linux

A free, general-purpose desktop operating system for everyday computers. It
has a familiar KDE Plasma desktop, apps from Flathub, and updates that arrive
as one tested image, with the previous version kept in case you want to go
back.

**[Download](https://linux.quineglobal.com/download)** ·
**[Website](https://linux.quineglobal.com)**

It's one system for whatever computer you have, and it also suits:

- **PCs that Windows 11 turns away:** a taskbar, a start menu, and no account
  or ads.
- **Older Intel Macs** that no longer get macOS updates. Support varies by
  model, and Wi-Fi on many is experimental (below): see
  [docs/MACS.md](docs/MACS.md) before installing.
- **Computers with a small SSD and a big hard disk:** the installer can put
  the system on one and your files and apps on the other
  ([Installing with a data disk](#installing-with-a-data-disk)).

> [!WARNING]
> **Wi-Fi on Macs from about 2011-2015 is experimental.** Their Broadcom chips
> (BCM4331, BCM4360), and the BCM4352 in some PCs, use Broadcom's own `wl`
> driver, which we haven't tested on a real machine yet. Have Ethernet or a
> USB Wi-Fi adapter at hand, and try Wi-Fi from the live ISO before
> installing. Broadcom no longer maintains the driver: known security holes in
> it stay open, and a system update can stop it working. It loads only on
> computers with one of these chips. Details, and how to turn it off:
> [docs/MACS.md](docs/MACS.md#broadcom-wi-fi).

The live ISO runs from a USB stick, so you can try it before installing.
Under the hood it's a [bootc](https://github.com/bootc-dev/bootc) image built
on [Aurora](https://getaurora.dev) (Universal Blue) and Fedora Kinoite. What's
next is in [TODO.md](TODO.md). The rest of this file is about building and
maintaining it.

## Building

The image is built in two repos:

- **[`quine-global/aurora`](https://forge.in.quineglobal.com/quine-global/aurora)**,
  our fork of [Aurora](https://github.com/ublue-os/aurora). Its workflow
  builds it with Aurora's own `just build` and publishes it as
  `forge.in.quineglobal.com/quine-global/aurora:stable`. Changes that
  have to happen *inside* Aurora's build (its package set, build scripts,
  the Kinoite base it starts from) go there, as commits on the fork.
- **This repo's `Containerfile`**, which builds the quine-linux bootc image
  on top of that. It first upgrades Aurora to Fedora's latest packages (the
  `updated` stage, every build): Quine Linux is bleeding edge, ahead of
  what Aurora's `stable` has caught up to, and we fix what breaks. The
  kernel stays Aurora's, signed and paired with Universal Blue's prebuilt
  kernel modules; the initramfs is rebuilt from the upgraded packages.
  Why, and what we'd do to be stable instead: [docs/UPSTREAM.md](docs/UPSTREAM.md).
  Then it layers in everything under `overlay/`, plus a
  `kmod-builder` stage that compiles the CS8409 mic-fix kernel module (see
  [Hardware-specific patches](#hardware-specific-patches) below). Anything a
  `RUN` step on top of Aurora can do belongs here, not in the fork. Its
  workflow publishes `forge.in.quineglobal.com/quine-global/quine-linux`,
  and the live ISO and disk image (to MinIO). Installed systems pull and
  update from the same image as `registry.quineglobal.com/quine-linux`, a
  pull-only name for it (Taskfile.yml's `UPDATE_IMAGE`).

Like Aurora, there's one installer: the live ISO's. There's no separate
install ISO.

[`Taskfile.yml`](Taskfile.yml) (requires [`task`](https://taskfile.dev)) is
the supported way to drive all of this — run `task` with no arguments to
list what's available. Notably:

- `task build-image` — builds the image on our published Aurora. To build
  on stock upstream Aurora instead, pass
  `BASE_IMAGE=ghcr.io/ublue-os/aurora:stable`; on a local build of the fork,
  `BASE_IMAGE=localhost/aurora:stable`. Builds locally, as root, with podman, or
  docker if podman isn't installed (force either with
  `CONTAINER_RUNTIME=docker|podman`). Every task below works with either;
  under docker, images are copied via skopeo into a
  `quine-containers-storage` volume for `bootc-image-builder` to read.
- `task build-disk-image` — builds a ready-installed disk image (qcow2)
  via `bootc-image-builder`, landing in `output/qcow2/disk.qcow2`. It has
  no user: plasma-setup creates the first one at first boot. It's a 24 GiB
  disk (`disk/config.toml`), so it fits a 32 GB stick; written to a bigger
  disk (`qemu-img convert -O raw … /dev/…`), or a VM's disk enlarged
  (`qemu-img resize`), the root grows to fill it at the next boot
  (`quine-grow-root.service`, `overlay/usr/libexec/quine-linux/grow-root`).
  Installs from the live ISO aren't touched.
- `task build-live-iso` — builds a live ISO (`live/`, after Aurora's):
  boots into a Quine Linux session with Anaconda WebUI to install it,
  landing in `output/live/Quine-Linux-Live.iso`. Podman only.
- `task test:stage` / `task test:boot` — stage the locally-built image as
  this machine's next boot target (`bootc switch`), optionally rebooting
  into it immediately. The fast way to test a change — especially the
  kernel module — against the real running system, without building an ISO
  or reinstalling anything.
- `task revert` — rolls back to the previously-booted deployment and
  reboots, undoing a `test:boot` switch (or any other deployment change) if
  something's wrong.

Equivalently, by hand:

```sh
sudo podman build -t quine-linux -f Containerfile .
```

To build the Aurora fork yourself (Linux, with buildah, cpp, just >= 1.46,
skopeo, jq, yq and cosign), in a clone of `quine-global/aurora`:

```sh
sudo just build --image aurora --tag stable --flavor main   # -> localhost/aurora:stable
```

An ISO can then be generated from the built image with `bootc-image-builder`
(`ghcr.io/osbuild/bootc-image-builder`; the project now lives in
[osbuild/image-builder](https://github.com/osbuild/image-builder), and the old
`quay.io/centos-bootc/bootc-image-builder` image is no longer updated).

## Building everything

The image installs Quine's own RPMs (layer-wizard, dnf-package-store,
swap-watchdog) from the forge's `quine` RPM group, which each app's
`rpm.yml` publishes. When those need building first (a change to one of
them, or after moving them to another owner, which leaves their packages
behind), run **Build everything** (`.forgejo/workflows/build-all.yml`)
instead of building each by hand:

1. It starts `rpm.yml` in the three app repos at once and waits for all of
   them; if one fails, it stops there and links the run.
2. Then it starts this repo's `iso.yml` and links that run. Tick
   **Also wait for the image build** to follow it to the end (about 3
   hours; a runner may stop a job at 3 hours, so it's off by default).

The stages and repos are the list at the top of `.forgejo/build-all.mjs`;
adding a dependency is a line there. It needs the secret `BUILD_ALL_TOKEN`:
a Forgejo token (scope `write:repository`) of an account that may run
Actions in those repos and this one, since the automatic token only reaches
this repo.

## Channels

Installed systems follow one of two release channels, tags of
`registry.quineglobal.com/quine-linux` (aarch64's end in `-arm64`):

| Channel | Tag | Gets |
|---|---|---|
| **Canary** | `canary`, and its old name `latest` | every build `iso.yml` makes (each push to `main`, daily, each release), by itself |
| **Production** | `production` | only what someone promotes from canary |

- **To promote:** on the forge, **Actions → Promote to production → Run
  workflow**. `build` is what to promote: `canary` (its newest build), a
  release (`v0.1.20`), a commit's first 12 digits or a date. It takes
  seconds: `.forgejo/promote.mjs` points the `production` tags at that same
  image, so its digest and signature stay and nothing is rebuilt. First it
  checks that both architectures' images exist, come from one commit, are
  signed, and aren't older than production's (tick **allow older** to take
  production back). `dry_run` only checks.
- **Production's downloads** are then built from that image by the same run
  (1-2 hours, once each runner is free; `.forgejo/production-media.sh`): a
  live ISO and disk image per architecture whose installs follow
  production, in MinIO's `releases/production/`, replacing the last ones.
  The website offers these unless the visitor picks canary, which gets the
  releases below. If one failed, promote the same build again: it makes
  only what's missing.
- **To switch a computer:** System Update → **Channel**, which asks for an
  administrator's password and downloads that channel's newest version for
  the next restart. Production is usually older than canary, so switching to
  it is a downgrade. Without the window:
  `sudo systemctl start quine-update-channel@production.service`.
- **New installs follow the channel they were downloaded from:** production
  from its downloads, canary from everything else (releases, daily builds;
  Taskfile.yml's `UPDATE_IMAGE`). Systems installed before 2026-12-29
  follow `latest`, so CI keeps moving that tag with `canary`; removing it
  would silently stop their updates.
- **Production isn't the `main` branch.** Every build of `main` goes to
  canary. A release (`v*`, below) is a numbered canary build with downloads;
  making one doesn't promote it.

## Versions

The image's version (its `org.opencontainers.image.version` label, which
System Update and `rpm-ostree status` show) is ours, from
`.forgejo/image-version.sh`: `0.1.9.fc45` for a release, and for every
other build, which reaches machines too, the newest release, the build's
date and its number that day: `0.1.9+20261211.1.fc45`. `fc45` is the Fedora
release, as in RPMs' release tags. Before 2026-12-11 images carried
Aurora's (`45.20261211.1`: Fedora 45, the date, the day's build).

## Releasing

On the forge: **Actions → Release → Run workflow**. It works out the next
version from the newest `v*` tag, tags `main` with it and pushes the tag.
The defaults (`bump: patch`, `pre: none`) make the next version:
`v0.1.4` → `v0.1.5`.
For the next beta there's a one-click **Actions → Beta release**: the same
as `bump: prerelease`, `pre: beta` (`v0.1.2` → `v0.1.3-beta.1` →
`v0.1.3-beta.2`). Once a day (10:00 UTC) Release also runs by itself and makes the
next patch release, unless `main`'s newest commit already has one. Not more
often: each release is about 28 GB on the forge's disk until MinIO's daily
pruner moves it out (nuknuk keeps the newest 8 at the same URLs). Both tag `main`'s newest commit that isn't marked
`[skip ci]`, since Forgejo wouldn't build a tag on one (those commits don't
change the image). The logic is `.forgejo/release-tag.sh`.
The tag push makes `iso.yml` build both architectures, upload the files to
`releases/<tag>/` and publish the Forgejo release. Choose `bump`:

| `bump` | From `v0.1.0-alpha.2` | From `v0.1.0` |
|---|---|---|
| `patch` / `minor` / `major` | `v0.1.1` / `v0.2.0` / `v1.0.0` | the same, plus `-<pre>.1` unless `pre: none` |
| `prerelease` (with `pre`) | `v0.1.0-alpha.3`, or `v0.1.0-beta.1` with `pre: beta` | `v0.1.1-alpha.1` |
| `finish-prerelease` (was `release`) | `v0.1.0` | an error: there's no prerelease to finish |

`version` (e.g. `1.0.0`) sets the version exactly instead. `dry_run` only
reports the tag it would make. It refuses to reuse a tag or go backwards.
Pushing the tag needs the repo secret `RELEASE_TOKEN`, a Forgejo token with
`write:repository`. The automatic token can push, but a tag pushed with it
doesn't start `iso.yml`.

## Installing with a data disk

The installer (the live ISO's Anaconda) has a **Data disk** step after the
storage steps. It can keep home folders, Flatpak apps, containers and swap on
a second disk, so a small system disk doesn't fill up. The iMac (a 32 GB SSD
next to a 1 TB hard disk) is the case it was made for.

- **Choosing:** pick an existing ext4, XFS or Btrfs partition that isn't on a
  disk being installed to. A partition labelled `hdd`, `data` or `quine-data`
  is preselected. Nothing on it is erased.
- **Reusing an earlier layout:** whatever is already on the partition is used
  again (`home-<user>/`, `flatpak/`, `podman-storage/`, `swapfile`). Create
  your account at first boot with the same user name as before to get your
  files back.
- **A fresh disk:** it gets `home/` (every user's home), `flatpak/` (the
  ISO's apps) and `podman-storage/`. `quine-data-disk-relabel.service` gives
  them SELinux labels at first boot.
- **How it works:**
  - The partition is mounted at `/var/hdd` (`nofail`), and its folders are
    bind-mounted into place in `/etc/fstab`.
  - The home binds have no `nofail`: if the disk is missing, boot stops
    instead of showing an empty home.
- **Code:**
  - the page is `live/anaconda-webui/` (upstream's source plus
    `steps.patch`, built in `live/Containerfile`'s `anaconda-webui` stage at
    the version Fedora ships);
  - the install step is `data-disk.ks` in `live/build.sh`;
  - the hand-made original is described in `docs/relocate-home-to-hdd.md`.

## overlay/

Files here mirror their path on the root filesystem and are baked into the
image via `COPY overlay/ /` in the Containerfile.

- `overlay/etc/...` — local/admin config. On the ostree-based image, content
  shipped here becomes the default `/etc` and is still locally overridable
  (3-way merged on upgrade), same as any package-installed `/etc` file.
- `overlay/usr/lib/systemd/...` — vendor-shipped units. `/usr` is replaced
  wholesale on each image build/upgrade, so anything here always matches the
  image and isn't meant to be hand-edited on a running system.

### overlay/etc/gitconfig

System-wide git config so every user on the box gets `main` as the default
init branch, not `master`.

### overlay/etc/systemd/system/rpm-ostree-cleanup.{service,timer}

Weekly, runs as root via systemd (not cron/sudoers): `rpm-ostree cleanup -b`
(leftovers of interrupted updates and of images no longer installed). The
previous version stays, so there's always one to roll back to; when an update
needs its space, System Update offers to remove it. Enabled at build time
via `RUN systemctl enable` in the Containerfile.

### overlay/etc/systemd/journald.conf.d/size-cap.conf

Continuous 500M journal retention cap instead of a periodic vacuum job.

### overlay/usr/lib/systemd/user/disk-cleanup.{service,timer}

Weekly, runs as the user, no privilege needed: `podman system prune -af`,
`flatpak uninstall --unused -y`, clears `~/.cache`. Enabled for every user
by `systemctl --global enable` in the Containerfile (and listed in
`overlay/usr/lib/systemd/user-preset/90-quine-linux.preset`, which on its own
does nothing: no one runs `systemctl --global preset` for files in the image).

### OS file compression: `quine-compress-os.service`

On a btrfs root, compresses the OS files (ostree's objects) with zstd, at
boot and after each system update, at idle priority. A sample of the image
came to about half its size. fstab's `compress=zstd:1` doesn't do it:
`systemd-remount-fs` can't remount a composefs `/`, and btrfs doesn't compress
files that ostree preallocates. `overlay/usr/libexec/quine-linux/compress-os`
has the details. To turn it off, create `/etc/quine-linux/no-os-compression`.

### SSH and GPG agents

Both run for every user, socket-activated (`systemctl --global enable` in
the Containerfile):
- `ssh-agent.socket`: holds SSH keys. Plasma sets `SSH_AUTH_SOCK` to it
  (`$XDG_RUNTIME_DIR/ssh-agent.socket`, from Fedora's
  `/etc/xdg/plasma-workspace/env/ssh-agent.sh`).
- `gpg-agent.socket`: GnuPG only. Its SSH emulation, `gpg-agent-ssh.socket`,
  is left off, so there's one SSH agent and `ssh-add` always means
  ssh-agent. To use a GPG key for SSH anyway:
  `systemctl --user enable --now gpg-agent-ssh.socket` and point
  `SSH_AUTH_SOCK` at `$(gpgconf --list-dirs agent-ssh-socket)`.

`~/.gnupg` is kept at mode 700 for every user
(`overlay/usr/share/user-tmpfiles.d/quine-gnupg.conf`, applied at each
login): created that way if it's missing, set back to 700 if something made
it world-readable.

KeyMaker (`io.github.tobagin.keysmith`), for making and managing SSH keys, is
preinstalled from our repo (`overlay/etc/flatpak/preinstall.d/quine-linux.preinstall`).
A machine that got Flathub's copy before that moves to ours like Central
Package does (`flatpak-to-quine-repo`, below).

### overlay/etc/xdg/kwinrc

KWin defaults for every user. The top-left hot corner that opens Overview
is off (`[Effect-overview] BorderActivate=9`). A user's own
`~/.config/kwinrc`, which System Settings writes, still overrides it.
It also turns on the Force Quit Monitor script (below), and drops the
minimize button from title bars, leaving maximize and close
(`[org.kde.kdecoration2] ButtonsOnRight=AX`); windows still minimize from
the taskbar and the window menu.

### GTK4 window border

GTK4 + libadwaita apps don't draw KDE's native chrome, so their windows get a
bright magenta/orange border (`window.csd`: libadwaita always forces
client-side decoration, plain GTK4 on KWin doesn't; GTK3 and Qt apps are
untouched). The CSS is `overlay/usr/share/quine-linux/gtk4-flag.css`. GTK4
has no system-wide user stylesheet and Flatpak apps can't see the host's
`/usr/share`, so `quine-gtk4-flag-border.service` copies it to
`~/.config/gtk-4.0/quine-flag.css` at each login and adds
`@import 'quine-flag.css';` to `gtk.css`
(`overlay/usr/libexec/quine-linux/gtk4-flag-border`). To turn it off:
`systemctl --user mask quine-gtk4-flag-border.service` and remove that line.

### Force Quit Monitor

Force Quit Monitor (`force-quit-gui`, from swap-watchdog) runs from login
and stays minimized, so swap-watchdog can show it when memory runs out
without starting anything. A KWin script
(`overlay/usr/share/kwin/scripts/quine-force-quit-monitor`) keeps it out of
the taskbar, Alt+Tab and the pager while it's minimized, and puts it back
when it's shown. KWin has to do this because a Wayland app can't ask for it
itself.

### The shutdown screen

From Shut Down, Restart or Log Out until the session ends, every screen
dims and shows a spinner while apps close. What apps ask while closing
("Save changes?") comes up above the dim, and a cancelled logout takes the
screen away. It's one package,
[quine-global/quine-shutdown-screen](https://forge.in.quineglobal.com/quine-global/quine-shutdown-screen),
an RPM from the forge's `quine` group (Containerfile, "Our own apps").
Its README explains how it works, how to preview it and how to test it.

### Skins

Skins (System → Skins) changes the window borders, the taskbar, the colors
and the wallpaper at once, from a gallery of skins: four of ours (Molten
Chrome, Neon Arcade, Toxic Slime, Rich Mahogany), plus any KDE theme package
(a .zip or tarball of window decorations, Plasma themes, color schemes, icons
or cursors) dropped on it. Restore Original Look puts back what was there
before. It's an RPM from
[quine-global/quine-skins](https://forge.in.quineglobal.com/quine-global/quine-skins)
(Containerfile, "Our own apps"); its README says how skins are made.

### The taskbar's pinned apps

Falkon is pinned where Aurora pins the default browser (Firefox, which stays
installed, just not pinned). For new users, the Containerfile changes Aurora's
panel layout. Users who already have a panel get the same once from Plasma
update scripts (`overlay/usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates/`:
`91-quine-pin-falkon.js` pins Falkon, `92-quine-unpin-browser.js` unpins the
browser), so what they pin or unpin afterwards stays.

### Wallpapers

New desktops get Plasma's Elarun (Containerfile), and so does the lock screen
(`overlay/etc/xdg/kscreenlockerrc`, over Aurora's, which follows Aurora's
current wallpaper); the login screen gets Nexus
(`overlay/usr/lib/plasmalogin/plasmalogin.conf.d/50-quine-wallpaper.conf`).
First-boot setup ("Welcome to Plasma Desktop") gets our own abstract gradient,
`overlay/usr/share/quine-linux/setup-wallpaper`, in place of Aurora's current
wallpaper (`overlay/usr/lib/tmpfiles.d/quine-setup-wallpaper.conf` says how).

### Falkon

Falkon is our fork's build, not Flathub's: quine-global/falkon (upstream
`master` plus our changes) builds it as a Flatpak with Flathub's manifest
(`.forgejo/flatpak/org.kde.falkon.json`, this checkout as the source) on every
push to `master`, and quine-global/flatpak-repo publishes it to
flatpak.quineglobal.com. It keeps Flathub's app ID, `org.kde.falkon`, so a
profile (bookmarks, passwords, `~/.var/app/org.kde.falkon`) carries over. It's
preinstalled from our repo by collection ID
(`overlay/etc/flatpak/preinstall.d/quine-linux.preinstall`), and machines
that have Flathub's move to ours the next time the network comes up
(`flatpak-to-quine-repo`, as for Central Package below). Like every Flatpak,
it updates when opened.

### Central Package

Central Package is Bazaar, the Flatpak app store, from our fork
(quine-global/bazaar): its CI builds the Flatpak from `main` (upstream with
our changes merged in) and quine-global/flatpak-repo publishes it to
flatpak.quineglobal.com. Ours says "Central Package" in its window title.
It's preinstalled from there (`overlay/etc/flatpak/preinstall.d/quine-linux.preinstall`,
by collection ID, over Aurora's entry for Flathub's). A machine that already
has Flathub's moves to ours the next time the network comes up:
`/usr/libexec/quine-linux/flatpak-to-quine-repo`, run first by
`quine-flatpak-preinstall.service`, reinstalls it from the `quine` remote
(the app's data stays; it only does so once ours is published).

Where an app is on both our repo and Flathub (Falkon, KeyMaker, Remmina),
Central Package shows and installs ours: our fork scores the `quine`
remote's copy above Flathub's. Remmina isn't preinstalled; ours is built
by quine-global/remmina from Flathub's manifest.

Its Curated page comes from `/etc/bazaar/curated.yaml`, which Aurora's common
layer ships and Bazaar reads from the host (`/run/host/etc/bazaar`). The
Containerfile renames its "Aurora Recommends" section to "Quine Recommends"
and replaces the banner's Aurora logo (loaded from getaurora.dev) with ours,
`overlay/etc/bazaar/quine-logo.png`.

It takes Plasma's colours: `overlay/etc/xdg/kdeglobals` turns on
`ColorizeAdwaita`, and our Flatpak may read `~/.config/gtk-4.0`, where
Plasma writes them. That setting is new in Plasma's master, so until a
release has it, kde-gtk-config is Fedora's rebuilt with upstream's two
commits (`kde-gtk-config/*.patch`, built by `xdg-desktop-portal/build.sh`).
Drop them once Plasma ships them: the build fails when they stop applying.

### System Update: `quine-update`

System Update (the one way to update), the status Kickoff's update bar
shows (`update-check`, `quine-update-check.timer`), the post-update "Is
everything working?" prompt and rollback, the switch between
[channels](#channels), and the uupd drop-ins (no nightly
update; skip rolled-back images; record failures) are all one package,
[quine-global/quine-update](https://forge.in.quineglobal.com/quine-global/quine-update),
an RPM from the forge's `quine` group (Containerfile, "Our own apps"). Its
README explains each piece. The only part elsewhere is the update bar
itself, in our Kickoff ("Kickoff (the start menu)", below).

### overlay/etc/systemd/system/cs8409-intmike-power-fixup.service

Hardware-specific fixup for the iMac19,2 internal mic (see below).

## Kickoff (the start menu)

Built from our fork,
[quine-global/plasma-desktop](https://forge.in.quineglobal.com/quine-global/plasma-desktop),
branch `quine-v<Plasma version>`, by `kickoff/build.sh` (`Containerfile`'s
`kickoff-builder` stage). The fork's CI runs the same script, on our
published image, for each push and pull request and for each branch its
rebase workflow makes, so a commit that doesn't build fails there rather
than here. Our changes:

- An update bar: "A system update is available" / "Restart to finish
  updating", from `quine-update-check.service`. **Update Now** runs
  `quine-update --update-now` (System Update), **Restart** Plasma's restart.
- While searching, a last row under the results, "Install “seahorse” from
  Bazaar", which opens Bazaar searching for the same words
  (`flatpak run io.github.kolunmi.Bazaar --search-for=…`).
- No favorites. Kickoff opens on Home, one grid: the new apps first, with a
  "New!" badge, then recently and frequently used apps, alternating
  (Plasma's usage history). The sidebar has no row for it; Escape in a
  category goes back to it.
- "New" is ours, everywhere in Kickoff: Flatpaks installed since the
  second-to-last Bazaar session started (or since the only one), so a new
  app stays marked until Bazaar has been opened twice since.
  `overlay/usr/libexec/quine-linux/new-apps` lists them (Kickoff runs it
  each time it opens): sessions from our Bazaar fork, which records when
  each starts (`~/.var/app/io.github.kolunmi.Bazaar/.local/state/bazaar/sessions`),
  install times from when the app's directory under `/var/lib/flatpak/app`
  (or the user's) was created.
- No Places tab (Computer, History, Frequently Used), so no tab bar: the
  footer is just the leave buttons. Home already shows recent and frequent
  apps, and Dolphin is where places are. The category sidebar, which took
  its width from that tab bar, is sized for its longest category name.

### The menu tree

`menu/` is the start menu, as directories: each directory is a folder in
Kickoff and each file in it an app, named as the file, holding the app's
desktop file ID. `tree -a menu` shows the whole menu.

```
menu/
  Internet/
    .icon               applications-internet (the folder's icon)
    Quple               com.quineglobal.Quple
  Utilities/
    Central Package     io.github.kolunmi.Bazaar
  Other/
    .everything-else    every app placed nowhere else
  .hidden               IDs in no folder and not found by search
```

- **It's the whole menu.** At build time
  `overlay/usr/libexec/quine-linux/build-menu` replaces Plasma's menu file
  (`/etc/xdg/menus/plasma-applications.menu`) with one that lists exactly
  these folders and apps, and writes each folder's name and icon
  (`/usr/share/desktop-directories/quine-menu-*.directory`). Apps' own
  `Categories` don't place them any more.
- **The file's name is the app's name**, in the menu, KRunner and the task
  manager: build-menu sets `Name` in the image's entries
  (`/usr/share/applications`), and quine-app-updates in Flatpak apps'
  entries as they're installed (the tree is in the image, at
  `/usr/share/quine-linux/menu`). One app can be in two folders, under
  one name.
- **Apps the tree doesn't mention** (what users install, anything new in an
  update) go to the folder with `.everything-else`. The build lists the
  image's own unplaced apps: place them, or add them to `.hidden`.
- **Hidden** apps get `NoDisplay=true`: not in the menu or search, but they
  still open files and run by command.
- **Users' own changes** (Menu Editor) still apply on top.
- Folder names aren't translated: they're the directories' names.
- An app in the tree that isn't installed (a Flatpak before first boot, the
  installer outside the live ISO) just isn't shown; `live/build.sh` runs
  build-menu again after adding the installer.

## The Trash portal

Sandboxed apps (every Flatpak) trash files through xdg-desktop-portal's
Trash portal, which answers a failure with a bare 0, so apps can only say
"Trash portal failed". We rebuild Fedora's package
(`xdg-desktop-portal/build.sh`, release `.quine`) with one patch of ours,
`0001`: a failed `TrashFile` returns a D-Bus error saying why. GLib passes
it on, so an app's "couldn't trash" message includes the reason.

Until 1.22.2, the portal also refused to trash anything if the trash folder
(`~/.local/share/Trash`, its `files` or `info`) wasn't exactly 0700, and we
carried upstream's fix (flatpak/xdg-desktop-portal#2088) as a second patch.
1.22.2 has it: such a folder now only logs a warning.

## Update checks with layered packages

On a machine with packages layered on the image (Layer Wizard, `rpm-ostree
install`), stock rpm-ostree's cached update check never sees a new image:
it asks for the image metadata of the booted commit, a local merge commit
that has none, the error is ignored, and `rpm-ostree upgrade --check` and
Discover say there's no update while `rpm-ostree upgrade` would find one
(coreos/rpm-ostree#4891, closed upstream in 2024 though the code is
unchanged). We build rpm-ostree from our fork,
[quine-global/rpm-ostree](https://forge.in.quineglobal.com/quine-global/rpm-ostree),
which asks for the base image's commit instead.

It's built like KWin, from our fork's commits ("Packages built from our
forks"): those on the fork's `main` that upstream's main lacks, which also
makes `main` the branch PRs to coreos/rpm-ostree come from. When upstream
has the fix, drop the commit and the `rpm-ostree-builder` stage.

## Packages built from our forks

KWin and rpm-ostree are Fedora's packages rebuilt with our changes, which
live as commits on our forks on the forge, not as patch files here.
`forks/build.sh` takes Fedora's source RPM of the version the image ships,
adds the fork's commits that the upstream base lacks as patches, and
rebuilds it with release `.quine` (through `xdg-desktop-portal/build.sh`).
The base comes from our pull mirror of upstream (`mirror-…`).

| Package | Fork, branch | Base |
|---|---|---|
| kwin | quine-global/kwin, `quine-v<version>` | KDE's tag `v<version>` |
| rpm-ostree | quine-global/rpm-ostree, `main` | upstream's `main` |

KWin's branch for 6.8.1 carries: menus you can drag through ("Menus you can
drag through"), popups that close after unlocking (activation resync on
screen unlock), and screenshots and the colour picker not crashing without
a GPU. The fork makes `quine-v<version>` for each
new KDE release itself, daily (`.forgejo/workflows/rebase.yml` on its `quine`
branch), and until there's one for the image's version, `forks/build.sh`
puts the newest branch's commits on that version. A commit that conflicts
stops the build, and has to be redone by hand on the fork (its README). Each fork's own CI
(`.forgejo/workflows/build.yml` there) builds it the same way on every push.

## The Accessibility page

System Settings' Accessibility page (`kcm_access`) is built from the same
fork and branch as Kickoff, by `access/build.sh` (`Containerfile`'s
`access-builder` stage), and replaces the stock plugin. Our change: on
Zoom/Magnifier, the zoom factor (and pixel grid zoom) take a decimal point;
upstream checks their text as an integer, so typing "." does nothing. Like
Kickoff, the build stops if the fork has no `quine-v<Plasma version>` branch.

## System Settings' sidebar

System Settings is built from our fork,
[quine-global/systemsettings](https://forge.in.quineglobal.com/quine-global/systemsettings),
branch `quine-v<version>` (KDE's release tag plus our commits), by
`systemsettings/build.sh` (`Containerfile`'s `systemsettings-builder`
stage); the image takes only `/usr/bin/systemsettings`, which has the QML
compiled in. Our change: while a category with subcategories is open
(Appearance, Input & Output, ...), the sidebar always shows both columns,
however narrow the window; upstream folds them into one, with a back
button, below 70 grid units, which includes the window's minimum size.
Categories without subcategories (Quick Settings, Printers) have one
column, as before.

Unlike plasma-desktop's, this fork has no rebase workflow yet: when the
image moves to a new Plasma, the build stops until someone makes
`quine-v<new>` (KDE's tag `v<new>` plus our commits).

## Launch feedback

Plasma shows a starting app as a spinning icon in the task manager, and stock
Plasma stops it after 5 seconds whether or not the app is up: a slow start
(a Flatpak waiting on a portal, a swapping machine) then looks like nothing
happened. Ours follows the launch instead (`taskmanager/startup-feedback.patch`
on plasma-workspace's `libtaskmanager`, `Containerfile`'s
`taskmanager-builder` stage):

- KDE starts each app in its own systemd unit (`app-<id>@….service`; a
  Flatpak moves on into `app-flatpak-<id>-….scope`). The icon spins while
  the launch's units run and no window of the app has appeared, matched by
  app id or by the window's process being in one of those units.
- A tray icon from the app also ends it: it started in the background.
- If the units end with no window: a notification, "<App> didn't open",
  adding that another copy is running, and may not be responding, when one
  is (a launch that hands over to a hung instance looks like this).
- After 3 minutes: "<App> is still starting", with **Keep Waiting** (asks
  again 3 minutes later) and **Stop <App>** (stops its units).
- A launch with no unit to follow ends after the usual timeout, as before.
- Apps with `StartupNotify=false` get no feedback, as before.

The 3 minutes is `StillStartingTimeout` in `~/.config/klaunchrc`,
`[TaskbarButtonSettings]`, in seconds. Wayland only (X11 is unchanged).
The busy cursor still stops after its own timeout, as KWin draws it.

## The taskbar

Plasma's edit mode (a zoomed-out desktop, panel settings with a dozen
options, Add Panel a click away and no Delete on a panel's right-click) is
gone. Instead:

- **The shell is locked** (Plasma's own lock, set by
  `overlay/usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates/92-quine-taskbar-locked.js`):
  Plasma then refuses edit mode and hides Add Widgets, Add Panel and Remove.
  Pinning apps to the taskbar still works. Plasma's `unlock_widgets.js`, which
  would unlock it, is removed (`Containerfile`).
- **Panels don't float**: always flush at the screen edge (same script).
- **Right-click the taskbar → Taskbar Settings…** opens System Settings'
  **Taskbar** page (Appearance): position (bottom, top, left, right) and the
  widgets on it (add from a short list, remove, move earlier or later), plus
  removing any extra panel. The page changes the shell through plasmashell's
  scripting interface on D-Bus (`evaluateScript`), unlocking it for the
  length of one change. `taskbar/` (built by the `Containerfile`'s
  `taskbar-builder` stage): `kcm/` is the page, `menu/` the right-click
  menu (`com.quineglobal.taskbarmenu`, a containment actions plugin, which
  replaces Plasma's standard panel menu).
- **The desktop's right-click menu** loses its greyed-out Enter Edit Mode.

Not the kiosk lock (`plasma/plasmashell/unlockedDesktop` in kdeglobals'
action restrictions): under it plasmashell refuses all D-Bus scripts, the
Taskbar page's included. The menu changes take effect from the next login
after the update. The page offers the widgets in `taskbar/kcm/taskbarkcm.cpp`
(`offers()`), with our names for them.

## Administrator prompts

Stock Plasma's password dialog (polkit's KDE agent) handles one request at a
time and turns down every other one while a dialog is open, with nothing on
screen to say so. Dolphin's "Act as Administrator" opened two dialogs at
once, and the dialog could open behind the active window. Together that left
admin folders failing with "Access denied to ." while an unseen dialog sat
open, until someone answered it or restarted the agent. Ours (`admin-auth/`,
`Containerfile`'s `admin-auth-builder` stage, which rebuilds each package
from Fedora's own source RPM plus one patch):

- **The dialog** (`polkit-kde.patch`): a request that comes while a dialog is
  open waits its turn. The open dialog comes to the front, and a notification
  says another program is waiting, with **Show** to bring the dialog up. A
  dialog whose asking process has exited closes, along with any waiting
  request of that process.
- **polkit-qt** (`polkit-qt-1.patch`): tells the agent which request polkit
  cancelled, so the right one closes when several are open or waiting.
- **Dolphin's admin mode** (`kio-admin.patch`): the job that watches for the
  authorization to expire no longer asks for the password itself (that was
  the second dialog). It waits for the folder's own prompt. Calls to the root
  helper wait up to 10 minutes for the password instead of D-Bus's
  25 seconds, and a failed or cancelled prompt says "Authentication as
  administrator failed or was cancelled." instead of "Access denied to .".
- **KWin** (`overlay/etc/xdg/kwinrulesrc`): the dialog opens in front, with
  focus, despite focus-stealing prevention.

If a new version moves the patched code, the build stops and says which patch
didn't apply.

## Menus you can drag through

Press on a menu bar item, keep the button down, move to an item and let go:
that picks it, as on Windows and macOS. Under Plasma's Wayland session it
didn't work in GTK3 apps (Quple's menu bar, GIMP, Inkscape): the menu opened
but nothing highlighted until you let go. KWin keeps the pointer on the
window you pressed in for as long as a button is down, where other
compositors hand it to the menu once it opens (KDE bug
[477740](https://bugs.kde.org/show_bug.cgi?id=477740)). Ours (a commit on
quine-global/kwin, built into the image by the `kwin-builder` stage: see
"Packages built from our forks") lets the pointer move between a window and its own
menus while the button is down. The change is upstream's
[kwin!7359](https://invent.kde.org/plasma/kwin/-/merge_requests/7359), not
merged yet; drop ours once a KWin with it ships.

**Opting an app out.** Qt has its own workaround for KWin's old behaviour,
and an app that relies on it could misbehave. An app can keep the old
behaviour, by its Wayland app ID (its desktop file name), in `kcminputrc`:

```ini
[PopupPointerFocus]
OptOut=org.example.App,org.example.Other
```

`/etc/xdg/kcminputrc` for every user (none listed today), or
`~/.config/kcminputrc` for one, e.g.
`kwriteconfig6 --file kcminputrc --group PopupPointerFocus --key OptOut org.example.App`.
KWin reads it as it changes, with no logout.

## Our RPM repo

Every machine has our RPM repo, `quine-linux`
(`repos/quine-linux.repo` → `/etc/yum.repos.d/`): the forge's quine-global
`quine` group, public at https://packages.quineglobal.com/quine-linux/rpm/
(petersweb-infra's `edge.nix` passes only dnf's requests through to the
forge, with the login `quine` / `linux`, which keeps crawlers out and isn't a
secret). It's for what people install themselves (`dnf install`,
`rpm-ostree install`, layer-wizard); our apps in the image come with the
image.

- **Priority 10** (dnf's default is 99): a package that's here and in
  Fedora's repos comes from here, whatever the versions. That's how our
  builds of Fedora packages (qtermwidget, below) replace Fedora's.
- **Signed:** each package with the Quine Global Packages key
  (`gpgcheck=1`; app-build signs them, its README "Signing"), the index
  with the forge's key (`repo_gpgcheck=1`). Both public keys are in
  `repos/`, installed in `/etc/pki/rpm-gpg/`. dnf refuses an unsigned
  package from it ("The package is not signed").
- **Skipped when unreachable** (`skip_if_unavailable`), so it never stops an
  update.
- **Added last** in the Containerfile: the build's own `dnf install`s would
  otherwise take our apps from it, signature check included.
- **Put back by layer-wizard** before it installs a `.qsi`: if the repo is
  missing (an image from before it), disabled, or not at priority 10, it
  installs its own copy (quine-global/layer-wizard's `packaging/quine-repo/`,
  a copy of `repos/`: change both together). If another enabled repo has
  priority 10 or better, it stops instead.

## qtermwidget

`dnf install qterminal` gets our **qtermwidget**, the terminal widget
qterminal draws with, instead of Fedora's: Fedora's qterminal, our
qtermwidget, from the repo above by its priority. Ours keeps bold (and other)
faces' glyphs in their cells, where Fedora's lets a bold word spill over the
next character (`qtermwidget/bold-glyphs-on-grid.patch`, from
quine-global/qtermwidget's `bold-glyphs-on-grid` branch; patches are
developed there, then copied here).

It isn't in the image. `.forgejo/workflows/qtermwidget.yml` builds it daily
for both architectures (`qtermwidget/build.sh`): Fedora's source RPM of its
newest qtermwidget, for the Fedora release the image is on, with Fedora's
spec plus `qtermwidget/*.patch`, release `<Fedora's>.quine<N>`, N counting
the commits that changed `qtermwidget/`. It only builds and uploads when
that release isn't published yet, so when Fedora updates qtermwidget or a
patch changes. A push that only touches `qtermwidget/` doesn't build the
image (`iso.yml`'s `paths-ignore`). If a new qtermwidget moves the code, the
patch stops applying and the workflow fails and says so.

## Signed images

Images are signed with GPG, by the **"Quine Global Packages"** key, the same
key that signs our dnf and apt repos (`06249465F4C6A0A851211266772797169CE1D647`,
public at `overlay/etc/pki/containers/quine-linux.gpg` and
packages.quineglobal.com/quine-packages.asc).

- **CI** (`iso.yml`, "Sign the image"): after the push, `skopeo
  standalone-sign` signs the image's manifest digest and uploads the signature
  to MinIO's public `sigstore/` (one file per digest, `quine-linux@sha256=<hex>/
  signature-1`). The next step checks it's served, and fails the build if
  not. Secrets: `IMAGE_SIGNING_KEY` (armored; job-level env only, never a step's: iso.yml says why) and `IMAGE_SIGNING_PASSPHRASE`.
- **The channel tags move last**: CI pushes only the commit's tag, signs and checks
  it, then copies it to `canary`, `latest` and the other tags with its digest kept
  ("Tag the signed image"). Pushing each tag separately can give one image
  several digests, of which only one is signed.
- **The image**: `/etc/containers/policy.json` requires that signature for
  `registry.quineglobal.com/quine-linux`
  (`overlay/usr/libexec/quine-linux/add-image-signing-policy`), and
  `/etc/containers/registries.d/quine-linux.yaml` says where signatures are.
- **Which installs check it**: those whose deployment follows
  `ostree-image-signed:…`, which is what the disk image sets up. The live
  ISO's installs follow `ostree-unverified-registry:…` (no check);
  `sudo bootc switch --enforce-container-sigpolicy
  registry.quineglobal.com/quine-linux:<channel>` turns checking on for one.
- **Before signing existed** (until 2026-11-21) a disk-image install couldn't
  update at all: it demanded a signature nobody made. Such a machine needs,
  once, `sudo bootc switch registry.quineglobal.com/quine-linux:canary`
  (unverified), and after updating to a signed image, optionally the
  `--enforce-container-sigpolicy` switch above.

## Preinstalled apps

The Flatpak apps every install gets (Central Package, Firefox, Audacity,
Quple, …) are listed in `/usr/share/flatpak/preinstall.d/` (Aurora's) and
`overlay/etc/flatpak/preinstall.d/quine-linux.preinstall` (ours), and installed by
`flatpak preinstall`. Aurora's `flatpak-preinstall.service` runs it once at
boot. On a Wi-Fi desktop that's before there's a network: every lookup fails
quietly, it ends with "Nothing to do", and the new system has no apps (a
desktop installed 2026-11-20). So NetworkManager's dispatcher
(`overlay/etc/NetworkManager/dispatcher.d/90-quine-flatpak-preinstall`) starts
`quine-flatpak-preinstall.service`, the same command, whenever a connection
comes up. Once everything's in it does nothing, and it never reinstalls an
app someone removed (Flatpak marks those as already preinstalled).

By hand: `sudo flatpak preinstall -y`.

## Quine Linux settings

System Settings has a **Quine Linux** category for our own settings
(`settings/`, built by the Containerfile's `settings-builder`): the
category is `settings/categories/settings-quine.desktop`, and each page is a
QML System Settings module whose JSON names `quine` as its parent category.

- **App Updates** (`settings/appupdates`, `kcm_quine_appupdates`): whether
  apps update when they're opened ([below](#app-updates-on-launch)), and
  exceptions for single apps. It's the system's setting, for everyone:
  **Apply** asks for an administrator's password and writes
  `/etc/quine-linux/app-updates.conf` through
  `pkexec /usr/libexec/quine-linux/app-updates-set` (polkit action
  `com.quineglobal.app-updates.set`), which takes JSON on stdin and refuses
  anything else.

- **Credits** (`settings/credits`, `kcm_quine_credits`):
  [below](#credits).

## Credits

System Settings → Quine Linux → **Credits** names the people behind what's in
the image, with licenses: many of them ask for that (the wallpapers are
CC-BY-SA, for one). It shows `/usr/share/quine-linux/credits.json`, which
`overlay/usr/libexec/quine-linux/build-credits` writes at the end of each
build from the packages installed and the wallpapers' own metadata, so those
need no upkeep. The rest is by hand, in `credits/extra.json`: **when you add
something that isn't a package** (vendored code, artwork, a download), credit
it there. Apps from Flatpak carry their own credits.

## App updates on launch

(Where every Quine app is published and how each updates:
[docs/DISTRIBUTION.md](docs/DISTRIBUTION.md).)

A Flatpak app updates when it's opened, not on a schedule: opening it checks
its repo, and if there's a newer version, a small "Updating <App>…" window
(with **Skip**) installs it before the app starts. It doesn't depend on the
system's own update (uupd) and nothing runs in the background. All of it is
`overlay/usr/bin/quine-app-updates`. It runs on its own venv,
`/usr/lib/quine-linux/python`, with PyGObject installed by uv from
`python/uv.lock` (`python/pyproject.toml` says how to change it).

- **How launches go through it.** Flatpak exports each app's menu entry
  (`/var/lib/flatpak/exports/share/applications`, and
  `~/.local/share/flatpak/exports/…` for the user's own installation).
  `quine-app-launchers.path` notices apps being installed or removed and
  `quine-app-updates sync-launchers` parses each entry (GLib's key file
  parser, as GIO reads them) and writes a copy with
  `Exec=quine-app-updates launch <app id> -- <the original flatpak run …>`
  (and `DBusActivatable=false`, which would skip the Exec line) into
  `/var/lib/quine-linux/app-launchers` and
  `~/.local/state/quine-linux/app-launchers`. Those come first in
  `XDG_DATA_DIRS` (`/usr/lib/systemd/user-environment-generators/61-quine-app-launchers`,
  `/etc/profile.d/quine-app-launchers.sh`), so the menu, KRunner and pinned
  launchers use them. `flatpak run` typed in a terminal goes around it.
- **Names from the menu tree.** The same copies take each app's name in
  the [menu tree](#the-menu-tree) (Bazaar is **Central Package** there),
  and the tree's `.hidden` hides an app. Only the menu entry's `Name`
  changes (its translations dropped); the app's own windows and the
  Kickoff search row "Install … from Bazaar" keep the old name.
- **On launch:** if the app is already running, nothing. Otherwise one
  `flatpak remote-info` against its remote, at most 4 seconds: no newer
  commit, offline, or slow, and the installed version opens at once.
  Otherwise `flatpak update -y <app>` with the progress window; **Skip**
  stops it and opens the installed version, and a failed update says so in
  a notification and does the same.
- **New permissions:** if the new version's metadata asks for access the
  installed one doesn't have (`[Context]`, the bus policies), it asks first:
  **Update and Open** or **Open Without Updating**.
- **No password:** Flatpak's polkit policy lets the person at the computer
  update installed apps. An update that needs a new runtime is an install,
  which Aurora's rules allow for `wheel` without asking; anyone else gets
  polkit's prompt.
- **Turning it off.** It's the system's setting, for everyone:
  `/etc/quine-linux/app-updates.conf`, changed with System Settings →
  Quine Linux → **App Updates** ([above](#quine-linux-settings)), or
  `quine-app-updates off` (all apps) / `off <app id>`, `on` to undo,
  `status` to see, which ask for an administrator's password the same
  way. (Users' own `~/.config/quine-linux/app-updates.conf` no longer
  applies.) App developers:
  `flatpak build-finish --metadata=X-Quine=UpdateOnLaunch=false`, read from
  the installed app's metadata.

Tested in a Fedora 44 container against a local repo (updates, permission
changes, both opt-outs, offline, removed apps); not yet in a Plasma session.

## Hardware-specific patches

`docs/` and `patches/` hold write-ups and out-of-tree kernel module patches
for hardware quirks on the machines this image runs on, that don't fit
anywhere else in this repo:

- [`docs/imac19-2-mic-fix.md`](docs/imac19-2-mic-fix.md) — the internal mic
  on iMac19,2 capturing near-silence despite maxed gain; root cause, fix,
  and current verification status.
- `patches/snd-hda-codec-cs8409/` — the vendored driver source and patch
  backing that fix, built into `Containerfile`'s `kmod-builder` stage.
  Suspected of the iMac19,2's suspend hangs and on trial (the mic-fix doc,
  "Suspend hang").
- [`docs/imac19-2-speaker-fix.md`](docs/imac19-2-speaker-fix.md) — the
  internal speakers on iMac19,2, silent in September and working now: the
  investigation, kept for reference.
- **Broadcom Wi-Fi in 2011-2015 Macs (experimental, untested on hardware)**:
  Broadcom's `wl`, installed but off by our Aurora fork, and turned on by
  `overlay/usr/lib/udev/rules.d/70-quine-wl.rules` for three chips. See
  [`docs/MACS.md`](docs/MACS.md#broadcom-wi-fi).

## Software fork directions

Write-ups of problems found on this image that point at a fork/patch of an
upstream project, kept here before anyone's had time to act on them:

- [`docs/chromium-dbus-singleton-activation.md`](docs/chromium-dbus-singleton-activation.md)
  — not started: Chromium lacks D-Bus activation, so KDE + Flatpak can't
  dedupe a slow-starting launch, and repeated launcher clicks stack up full
  duplicate browser instances instead of forwarding to the existing one.
