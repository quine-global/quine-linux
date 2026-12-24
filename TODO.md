# TODO

What's next for Quine Linux. Take an item off when it's done; longer write-ups
go in `docs/` or `PROPOSALS/` and are linked from here.

## Older Macs

What works today is in [docs/MACS.md](docs/MACS.md).

- [ ] **Wi-Fi drivers for the 2011-2015 Macs.** Their Broadcom chips (BCM4331
      in the 2012 Mac mini, BCM4360 in later ones) need `broadcom-wl`, which
      the image doesn't have.
  - [ ] Build the `wl` module for our kernel and sign it, as the
        Containerfile's `kmod-builder` does the CS8409 one.
  - [ ] Load it only for the chips that need it, so it never takes over from
        `brcmfmac` or `b43` on others.
  - [ ] Have it in the live ISO too, so people can check before installing.
  - [ ] Test on a real 2011-2015 Mac.
- [ ] **iMac19,2 suspend:** finish the trial (5 long sleeps without a hang),
      then drop `quine-pm-trace`
      ([docs/imac19-2-mic-fix.md](docs/imac19-2-mic-fix.md#suspend-hang-on-trial-2026-12-01)).
- [ ] **Test more models** from the live ISO, and list each in docs/MACS.md
      and on linux.quineglobal.com/macs.
- [ ] **Moving files from macOS:** a step-by-step guide first, then decide
      whether a tool is worth it (nothing in the image reads APFS).
- [ ] **Macs with a T2 chip:** find out what they'd need (keyboard, trackpad,
      Wi-Fi and sound all go through drivers we don't ship).

## Installer and updates

- [ ] **Check image signatures on live ISO installs.** They follow
      `ostree-unverified-registry:`; only disk-image installs check
      (README, "Signed images").
- [ ] **Data disk step: offer to format a disk.** It only takes a partition
      that's already ext4, XFS or Btrfs, so a Mac's hard disk has to be
      formatted by hand first.

## Proposals waiting for a decision

- [ ] [App entry provenance](PROPOSALS/APP_ENTRY_PROVENANCE.md)
- [ ] [No orphaned units](PROPOSALS/NO_ORPHANED_UNITS.md)
- [ ] [Data disk at runtime](PROPOSALS/RUNTIME_DATA_DISK.md)
