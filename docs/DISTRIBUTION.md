# How Quine software reaches people, and updates

Quine Linux and the apps around it (Hyper, Quintodrome, KeyMaker, our own
RPMs) are built on our forge and published to a handful of public hosts.
This is the map: where each thing is downloaded from, what signs it, and how
it updates. How the hosts themselves run is in petersweb-infra's docs.

## The hosts

The forge (`forge.in.quineglobal.com`) is tailnet-only; everything people
outside download comes from one of these.

| Host | What | Notes |
|---|---|---|
| `registry.quineglobal.com` | Quine Linux's OS image (`registry.quineglobal.com/quine-linux`, channels `:canary` and `:production`) | Pull-only door to the forge's container registry; installed systems update from it |
| `flatpak.quineglobal.com` | Quine Linux's Flatpak repo | OSTree, collection `com.quineglobal.Flatpak`, branch `stable`, signed with `D8A7EB83CA7D77EFF171D12A98815AFF3222E41B`. Every install has it as the `quine` remote (`overlay/etc/flatpak/remotes.d/quine.flatpakrepo`) |
| `packages.quineglobal.com` | apt and dnf repos (Hyper's, for now) | `/hyper/deb` (suites `stable`, `canary`), `/hyper/rpm/{stable,canary}/`, signed with `06249465F4C6A0A851211266772797169CE1D647` (`/quine-packages.asc`). Filled from each GitHub release of Hyper by itself |
| `git.quineglobal.com` | Read-only git, including the Homebrew tap (`quine-global/homebrew-tap`) | The tap holds the `quine-hyper` and `quintodrome` casks and the Sparkle appcasts (`appcasts/*.xml`) the Mac apps read |
| `forge.in.quineglobal.com/<owner>/<repo>/releases/download/…` | Release files of public repos on the forge | The one public path on the forge: Quintodrome's appcasts and cask link here |
| `s3.quineglobal.com` | Quine Linux ISOs and disk images (`quine-linux/releases/<tag>/`; production's in `releases/production/`), and the Flatpak repo's storage | Anonymous download on `releases/` and `flatpak/` only |
| `github.com/quine-global/*` | Mirrors of our repos; Hyper's releases | Hyper's installers and packages are downloaded from GitHub releases |
| `linux.quineglobal.com` | The website | Offers production's downloads, read from `releases/production/<arch>.json`, unless the visitor picks canary (the forge's releases) |

## What updates how

| What | Installed from | Updates |
|---|---|---|
| Quine Linux itself | registry (bootc), on the canary channel (every build) or production (promoted ones; README "Channels") | When someone runs System Update (`quine-update`, or the update bar's Update Now), through Aurora's `uupd`; no nightly update (README "System Update") |
| Flatpak apps (ours and Flathub's) | `flatpak.quineglobal.com`, Flathub | **When opened**: `quine-app-updates` checks the app's repo and installs a newer version before it starts (README "App updates on launch") |
| Our RPM apps (layer-wizard, dnf-package-store, swap-watchdog) | the forge's `quine` RPM group, built into the image | With the image |
| Our builds of Fedora packages (qtermwidget) | `packages.quineglobal.com/quine-linux/rpm/` (the forge's `quine` group), a repo every machine has with priority, so they replace Fedora's (README "Our RPM repo"); built daily by quine-linux's `qtermwidget.yml` | With dnf/rpm-ostree, like Fedora's packages |
| Hyper, macOS | Homebrew cask `quine-hyper` or the dmg | Sparkle, from the tap's `hyper-*.xml` appcasts; downloads in the background and installs when Hyper quits |
| Hyper, Linux | `packages.quineglobal.com` (apt/dnf), the AppImage, or the Homebrew cask | The package manager; Hyper's notification shows the command (`app/utils/linux-install.ts` in Hyper). Planned: the Quine Flatpak repo, so `quine-app-updates` covers it |
| Hyper, Windows | the installer from GitHub releases | Hyper's own updater, against `hyper.quineglobal.com/update` |
| Quintodrome, macOS | Homebrew cask `quintodrome` or the zip | Sparkle, from the tap's `quintodrome-*.xml` appcasts; downloads from the forge's public release path |
| KeyMaker | `flatpak.quineglobal.com` (preinstalled), built by quine-global/keymaker's `flatpak.yml` | When opened, like every Flatpak |
| Falkon | `flatpak.quineglobal.com` (preinstalled, `org.kde.falkon`; machines with Flathub's are moved to it), built by quine-global/falkon's `flatpak.yml` from `master` (upstream plus our changes) | When opened, like every Flatpak |
| Remmina | `flatpak.quineglobal.com` (`org.remmina.Remmina`, not preinstalled; Central Package offers ours over Flathub's, and machines with Flathub's are moved to it), built by quine-global/remmina's `flatpak.yml` from `quine-v<version>` (an upstream release plus our changes) | When opened, like every Flatpak |
| Central Package (Bazaar) | `flatpak.quineglobal.com` (preinstalled; machines with Flathub's are moved to it, README "Central Package"), built by quine-global/bazaar's `flatpak.yml` from `main` | When opened, like every Flatpak |
| Quple, Linux | `flatpak.quineglobal.com` (preinstalled), `com.quineglobal.Quple`, built by quine-global/quple's `flatpak.yml`; calls open in the browser | When opened, like every Flatpak |
| Quple, macOS | Homebrew cask `quple` or the dmg | Sparkle, from the tap's `quple-*.xml` appcasts |
| pippin, Linux | `flatpak.quineglobal.com` (preinstalled), `dev.getpippin.Pippin` plus its sound extension `dev.getpippin.Pippin.FdkAac`, built by quine-global/pippin's `flatpak.yml` from `quine` | When opened, like every Flatpak |
| pippin, macOS | Homebrew cask `pippin` | `brew upgrade`; the cask is updated by quine-global/pippin's `macos.yml` on each tag |

## Signing keys (public halves)

- **Flatpak repo:** `D8A7EB83CA7D77EFF171D12A98815AFF3222E41B` (in the
  `.flatpakrepo` file).
- **apt/dnf repos, and each RPM in our `quine` group** (app-build signs
  them; machines check with `gpgcheck=1`): `06249465F4C6A0A851211266772797169CE1D647`,
  "Quine Global Packages", at `https://packages.quineglobal.com/quine-packages.asc`.
- **Sparkle (Hyper and Quintodrome):** Ed25519, `SUPublicEDKey`
  `PasstyI8TVmTzH+i0ICnqwn2Z6BpqwOjcMwpyKhSFXk=` in each app's Info.plist.
  The two apps share the key; their appcasts are separate.

## Publishing to the Flatpak repo

Apps' CI only build: each builds its Flatpak (in a privileged Fedora
container, since flatpak-builder needs bubblewrap; once per architecture)
and uploads a bundle to the bucket's
`flatpak/incoming/<app id>/<arch>/<UTC time>-<commit>.flatpak`
(KeyMaker's and Quple's `.forgejo/workflows/flatpak.yml` and
`.forgejo/flatpak-*.sh`). They need only the MinIO keys.

**quine-global/flatpak-repo** publishes: its workflow runs every 10 minutes
(seconds, with nothing waiting), imports the newest bundle of each app and
architecture, signs it into the repo, uploads the repo and clears what it
imported. It's the only thing that writes the repo, one run at a time, and
the only one with the signing key (`FLATPAK_GPG_KEY_B64`). Its README says
how to add an app.

An app opts out of updating on launch with
`flatpak build-finish --metadata=X-Quine=UpdateOnLaunch=false`.

## Gaps

- Hyper isn't in the Flatpak repo yet (its only Flatpak was a standalone
  `.flatpak` file on one release, which nothing updates).
- Quine Linux's own update still goes through `uupd` (now only when the
  user starts it); the plan is to move off it.
- The Mac apps check for updates once a day (Sparkle's schedule), not when
  they're opened.
