# Keeping up with upstream

Quine Linux is built from other people's moving parts. This is how they
move, what that breaks, and how we've chosen to live with it. At the
end: what we'd do to be more stable still.

## The layers

| Layer | What it gives us | How it moves |
|---|---|---|
| **Fedora** | Every package, and the source for each | Updates go stable in batches through Bodhi, most days. Mirrors pick each push up over the following hours. |
| **Universal Blue / Aurora** (our fork, `quine-global/aurora`) | A tested image: Kinoite plus Aurora's package set, and a signed kernel with prebuilt modules (akmods) | `stable` is a snapshot, rebuilt on Aurora's schedule after its own testing. It trails Fedora by days. |
| **Us** (`Containerfile`) | Our overlay, our apps, and patched builds of parts of Plasma (Kickoff, libtaskmanager) and of a kernel module (CS8409) | Every push to `main`, published straight to every machine on the canary channel; production gets the builds we promote (README "Channels"). |

Each layer is fine on its own. The trouble is where they meet, because they
move at different speeds.

## What goes wrong

### Lagging: the base is older than its source

We don't just install things on top of Aurora: we rebuild pieces of it with
our patches, and a rebuilt piece has to match the rest exactly. Our
libtaskmanager replaces one file inside Plasma, and only works against the
Plasma it was built from. So the builder needs the source and `-devel`
packages of *exactly* the version in the image.

When Aurora's `stable` trails Fedora, that version is no longer Fedora's
newest, and Fedora's repos keep only the newest. Binaries get a second life
in `updates-archive`; **source packages get none**. On 2026-11-15 the image
had Plasma 6.8.2 while Fedora had moved to 6.8.3, `dnf download --source`
found nothing (and still exited 0), and the build broke.

### Too soon: two parts of one build see different worlds

A Fedora push reaches mirrors over hours. Two downloads minutes apart can
hit two mirrors, one with the push and one without. On 2026-11-16 one stage
of our build upgraded to Plasma 6.8.3 from a current mirror, and the next
stage asked a stale one for the matching `-devel` packages, which it didn't
have yet.

### Pinning: a pin holds still while the world moves

Pinning (an exact version, a digest, a snapshot) makes builds repeatable,
but a pin rots. What it points to disappears upstream (see above), security
fixes wait until someone bumps it, and the longer it sits, the bigger and
riskier the eventual bump. A pin is only as good as the archive behind it.

### Old versions are hard to get back

| Thing | Kept? |
|---|---|
| Fedora binary RPMs | Newest in `updates`; older in `updates-archive` |
| Fedora source RPMs | **Newest only.** No archive repo |
| Fedora builds of any version | Koji (`kojipkgs.fedoraproject.org`), every build, binaries and sources, but as files, not a repo |
| KDE release tarballs | `download.kde.org`, indefinitely |
| Container tags (`aurora:stable`) | Move; old digests vanish once nothing refers to them |
| Our Pulp mirrors | Today they mirror upstream exactly (`mirror_content_only`), so they drop old versions when upstream does |

## Our strategy: new, but only on purpose

Our Aurora fork takes Fedora's updates in every daily build. Quine Linux is
built on one of those builds, locked by digest in `aurora/Containerfile`, and
moves when Dependabot's pull request for a newer one is merged (until
2026-12-31, every build took the newest of everything). Builder stages hold
the locked packages at their versions, so our patches are built against
exactly what ships.

The price: a security fix waits for someone to merge it.

## If we wanted to be stable instead

The same building blocks, used to hold still and move deliberately:

1. **Build from snapshots, not live mirrors.** Point every build's dnf at
   Pulp (`pulp.in.quineglobal.com`, which already mirrors Fedora, its source
   repos, and the COPRs and other repos Aurora uses), and build against a
   *named repository version* instead of whatever synced last. A build is
   then repeatable: the same commit and the same snapshot give the same
   image.
2. **Keep the past.** Switch Pulp's sync policy from `mirror_content_only`
   to `additive`, so a package stays once we've seen it, source RPMs
   included. That's the archive Fedora doesn't keep for sources. Raise
   `retain_repo_versions` and budget the disk for it.
3. **Mirror what we patch.** Forge mirrors of `plasma-workspace` (like our
   `plasma-desktop` fork for Kickoff) give us any version's source,
   permanently, from our own infrastructure.
4. **Lean on the two channels** (since 2026-12-29, README "Channels").
   Builds go to `canary`, and promotion to `production` re-tags the
   already-built image. What's left for stability: require the VM test and
   some time on our own machines before promoting, and make production what
   new installs follow.
5. **Follow Aurora instead of overtaking it.** Drop our fork's
   `dnf upgrade`, or limit it to `dnf upgrade --security`, so we ship Aurora's tested
   package set plus security fixes.
6. **Bump on purpose.** Done: `aurora/Containerfile`.

Most of this infrastructure already exists (Pulp, the forge's registry and
mirrors, the VM test). Being stable would mostly mean wiring the build to
it and adding the promotion step, at the cost of shipping new upstream work
later and maintaining the archive.
