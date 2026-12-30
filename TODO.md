# TODO

What's next for Quine Linux. Take an item off when it's done; longer write-ups
go in `docs/` or `PROPOSALS/` and are linked from here.

## Older Macs

What works today is in [docs/MACS.md](docs/MACS.md).

- [ ] **Test Wi-Fi on a real 2011-2015 Mac**, installed and from the live ISO.
      The image has Broadcom's `wl` driver for them
      ([docs/MACS.md](docs/MACS.md#broadcom-wi-fi)); nobody has run it yet.
- [ ] **iMac19,2 suspend:** finish the trial (5 long sleeps without a hang),
      then drop `quine-pm-trace`
      ([docs/imac19-2-mic-fix.md](docs/imac19-2-mic-fix.md#suspend-hang-on-trial-2026-12-01)).
- [ ] **Test more models** from the live ISO, and list each in docs/MACS.md
      and on linux.quineglobal.com/macs.
- [ ] **Moving files from macOS:** a step-by-step guide first, then decide
      whether a tool is worth it (nothing in the image reads APFS).
- [ ] **Macs with a T2 chip:** find out what they'd need (keyboard, trackpad,
      Wi-Fi and sound all go through drivers we don't ship).
      Look at the t2linux project's kernel patches and firmware steps first.
- [ ] **Macs with an Apple chip (M1 or later):** find out what support would
      take, starting from Asahi Linux and Fedora Asahi Remix: which models they
      cover, their startup setup, and whether their kernel and drivers can go
      into our aarch64 image. Then decide whether it's worth it. Until then
      docs/MACS.md and linux.quineglobal.com/macs say it can't be installed.
- [ ] **Quine Linux in a virtual machine on an Apple chip Mac:** try the
      aarch64 image in one, and say on the site if it works.

## Installer and updates

- [ ] **Check image signatures on live ISO installs.** They follow
      `ostree-unverified-registry:`; only disk-image installs check
      (README, "Signed images").
- [ ] **Data disk step: offer to format a disk.** It only takes a partition
      that's already ext4, XFS or Btrfs, so a Mac's hard disk has to be
      formatted by hand first.

## Storage for old releases

- [ ] **Archive old release images instead of deleting them.** The registry
      keeps every `v*` image, and they add up. The plan (2026-12-28) is to add
      storage first, hard disks connected to various nodes, then explore
      archival options. Until then, don't delete old releases to make room.

## Licenses

From the audit of 2026-12-28; what's credited where is in the README,
"Credits".

- [ ] **Packages without their license text.** About 107 of 1,317 source
      packages have none in the image (libdrm, tailscale, jxrlib and others),
      and MIT and BSD ask for it. The build log's `credits:` line lists the
      packages that mark no license file. Add the texts, or report it to
      whoever packages them.
- [ ] **Who drew Aurora's characters?** The account pictures (echo, lumina,
      phlip, scope, tina, vincent) and Central Package's banners name no
      artist or license. Ask Aurora, then fix the entry in
      `credits/extra.json`. The two Framework color profiles have no source
      either.
- [ ] **Closed or unusual terms we get from Aurora:** `uld` (HP's printer
      driver, "Proprietary"), `libfdk-aac`, `mpeghdec` and `liblc3plus`
      (Fraunhofer). Check that we may redistribute them, or remove them.

## Proposals waiting for a decision

- [ ] [App entry provenance](PROPOSALS/APP_ENTRY_PROVENANCE.md)
- [ ] [No orphaned units](PROPOSALS/NO_ORPHANED_UNITS.md)
- [ ] [Data disk at runtime](PROPOSALS/RUNTIME_DATA_DISK.md)
