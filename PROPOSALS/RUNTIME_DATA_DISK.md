# Proposal: set up the data disk at runtime, not only in the installer

Status: **proposed, not implemented**. Written 2026-12-06.

## Problem

The installer's **Data disk** step (README "Installing with a data disk")
is the only thing that moves homes, Flatpaks and container storage to a
second disk. It runs as `data-disk.ks` (`live/build.sh`) at the end of an
Anaconda install, writes `/var/hdd` and the bind mounts into `/etc/fstab`,
and leaves a flag for `quine-data-disk-relabel.service`. After that, nothing
in the image knows about data disks.

Several ways of getting Quine never run the installer:

- **Rebasing** from Aurora (or any bootc image): `rpm-ostree rebase` /
  `bootc switch` to `registry.quineglobal.com/quine-linux`.
- **The disk image** (`task build-disk-image`), written straight to a drive.
- **A disk added later** to a machine that's already installed.

On a small system disk that matters. On 2026-12-06 the iMac's rebase from
Aurora to Quine failed partway (`min-free-space-percent '3%' would be
exceeded`) with 309 MB free on its 23.5 GiB btrfs pool. That machine has a
data disk, but it was set up by hand (`docs/relocate-home-to-hdd.md`), which
is what this proposal would replace.

## Plan

### 1. One script for both the installer and runtime

Move the body of `data-disk.ks` into
`overlay/usr/libexec/quine-linux/data-disk`. It takes a device and a target
root (`/` at runtime, the new deployment in Anaconda), and does what the
kickstart does now:

- mount the partition at `/var/hdd` (`nofail`);
- reuse `home-<user>/`, `home/`, `flatpak/`, `podman-storage/` and
  `swapfile` if they're already there, and create what's missing;
- write the fstab block (home binds without `nofail`, the rest with it);
- set the relabel flag if it created anything.

`data-disk.ks` becomes a thin wrapper that reads `/run/quine-data-disk.json`
and calls the script. Then the installer and the runtime tool can't drift
apart.

### 2. Detect a candidate disk

A oneshot at boot (`quine-data-disk-detect.service`, after
`local-fs.target`) looks for a partition that:

- is ext4, XFS or Btrfs, and not on the system disk;
- isn't already in `/etc/fstab`;
- is labelled `hdd`, `data` or `quine-data` (the same labels the installer
  preselects), or has a large share of free space.

It **only offers**. Nothing is mounted or changed without the user agreeing.
The offer is a KDE notification ("A second disk can hold your files and
apps…") that opens the setup page. It's also a page in the first-run flow
and in the upgrade wizard (see below).

### 3. Apply it at the next boot, not live

At runtime the home folder, `/var/lib/flatpak` and container storage are in
use and full. Copying them under a running session isn't safe. Instead:

1. The setup page, a polkit-authorised helper, writes the choice to
   `/var/lib/quine-linux/data-disk-pending.json` and asks to reboot.
2. At the next boot, `quine-data-disk-apply.service` runs before
   `systemd-user-sessions.service` and `display-manager.service`, like
   the relabel service:
   - **copy** what's on the system disk to the data disk (`rsync -aAXUHK`)
     for anything the data disk doesn't have yet: each user's home into
     `home-<user>/`, `/var/lib/flatpak` into `flatpak/`,
     `/var/lib/containers/storage` into `podman-storage/storage`;
   - run `data-disk` to write the fstab block;
   - mount everything, run `restorecon`, and only then delete the
     originals on the system disk that are now covered by binds. If any
     step fails, leave the originals, remove the fstab block, and record
     the error to show at login;
   - remove the pending file.
3. Plymouth shows progress. The copy can take a while on a hard disk.

`/etc/fstab` is in `/etc`, so it carries over to later deployments through
ostree's 3-way `/etc` merge, just as the installer's block does now.

### 4. Hook into the upgrade wizard

`DesktopLinuxNotes/OSTREE_REBASE_DISK_FULL.md` has the wizard check free
space on `/sysroot` before downloading. When there isn't enough and a
candidate data disk exists, the wizard should offer to set up the data disk
first (step 3, then a reboot) instead of only suggesting cleanup.

## Things to watch

- **A disk that's already mounted by hand** (like the iMac: `LABEL=hdd`
  already at `/var/hdd` with binds). Detection must recognise an existing
  `/var/hdd` and its binds and offer nothing, and must not add a second fstab
  block.
- **Removable disks.** A USB disk labelled `data` shouldn't hold a home
  folder: home binds have no `nofail`, so unplugging it would stop the boot.
  Only offer internal disks (`removable=0`, not USB).
- **Btrfs on the data disk** could hold subvolumes instead of folders. That's
  out of scope at first; folders work on all three filesystems.
- **The partition-split alternative** (`docs/hdd-partition-split-for-btrfs-pool.md`)
  grows the system pool onto the hard disk instead. It's more invasive
  (repartitioning, `btrfs device add`, the pool then depends on two disks),
  and this proposal makes it unnecessary for most machines.
- **What stays on the system disk:** the OS image itself
  (`/sysroot/ostree/repo`, 8.4G on the iMac), and briefly a second image
  during an update. On a 24 GiB disk an update that changes a lot can still
  be tight even with everything else moved, so the wizard's free-space check
  is still needed.
