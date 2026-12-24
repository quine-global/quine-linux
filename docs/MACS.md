# Quine Linux on older Macs

Quine Linux is a general-purpose OS. An older Intel Mac that no longer gets
macOS updates is one of the computers it suits, not what it's for: there's no
Mac edition and no Mac ISO. The public version of this page is
<https://linux.quineglobal.com/macs> (`html/macs.go` in
linux.quineglobal.com); change both together.

## Which Macs

| Mac | State |
|---|---|
| iMac 21.5" 2019 (iMac19,2) | In use: sound, microphone and camera work. Suspend is on trial ([the mic doc](imac19-2-mic-fix.md#suspend-hang-on-trial-2026-12-01)) |
| Other Intel Macs without a T2 chip | Untested. From about 2012 on, expected to boot (64-bit UEFI) |
| Intel Macs with a T2 chip (most 2018-2020) | Not supported |
| Apple silicon | Not supported; the arm64 image is for UEFI ARM machines and VMs |

Only call a model tested once someone has run Quine Linux on it.

## What's missing

- **Broadcom Wi-Fi, about 2011-2015** (BCM4331 in the 2012 Mac mini, BCM4360
  in later ones). The image (checked 2026-12-24, `0.1.20.fc45`) has
  `brcmfmac-firmware` and `b43-openfwwf`, but neither `broadcom-wl` nor
  `b43-firmware`, which these chips need. Use Ethernet or a USB adapter.
- **macOS disks.** Nothing in the image reads APFS. The installer erases the
  disk it installs to, and its Data disk step takes only ext4, XFS or Btrfs,
  so files have to be copied to another drive (ExFAT) first. Don't promise
  that an install keeps a Mac's files where they are.

## What we can say about updates

- The previous version is kept and can be booted or rolled back to. Going
  back is the user's choice, not automatic.
- `/usr` is read-only and images are signed, but installs from the live ISO
  don't check the signature yet (README, "Signed images"). Don't claim
  verified boot, or that malware can't touch the system.

What's planned for these is in [TODO.md](../TODO.md#older-macs).
