# Proposal: nothing transient outlives its purpose

Status: **proposed, not implemented**. Written 2026-12-08.

## Problem

On 2026-12-08, between 01:01 and 01:08, the iMac's session had a crash
storm: Spectacle aborted about 20 times and kwin_wayland segfaulted three
times (`coredumpctl list`). Each crash went through DrKonqi's two units:

- **`drkonqi-coredump-processor@.service`** (system, one per crash, started
  by `systemd-coredump@.service`): reads the crash from the journal and
  hands it to the user's session. It has `RuntimeMaxSec=5 minutes`.
- **`drkonqi-coredump-launcher@.service`** (user, one per connection to
  `drkonqi-coredump-launcher.socket`, `Accept=yes`): waits for the
  processor's handoff, then starts DrKonqi's dialog as its child. It has
  **no time limit** (`Restart=no`, `PartOf=graphical-session.target`, and
  nothing else bounding it).

With KWin restarting underneath them, two processors hit their 5-minute
limit and were killed (`Failed with result 'timeout'`). Their launchers
never got a handoff and never gave up: **16 of them were still running a
day later** (`ps`, `systemctl --user list-units 'drkonqi*'`), each holding
its socket connection. They cost little (about 1 MB each, no CPU), but:

- **The socket was full.** `drkonqi-coredump-launcher.socket` has
  `MaxConnections=16`; with 16 orphans holding connections it showed
  `NConnections=16`, `NRefused=13`, and logged "Too many incoming
  connections (16), dropping connection". So **DrKonqi silently stopped
  reporting crashes** for the rest of the session: every crash after the
  storm went unseen.
- **Nothing cleaned up.** No timeout, no idle exit, no parent to take them
  down short of logging out. `PartOf=graphical-session.target` would, but
  the session never ended.

The general failure is that a per-event helper waiting on another
per-event helper has no deadline of its own. When the other side dies,
the waiter becomes an orphan. Here it disabled a safety feature (crash
reporting) without telling anyone.

## Policy

**Every transient unit has a bounded life, owned by something that
outlives it.** Concretely, for every unit in the image (ours or upstream's)
that runs per event rather than for the session:

1. **A deadline:** `RuntimeMaxSec=` (or the program's own timeout on every
   wait), set from what the unit actually does plus margin, never infinite.
   Per-event means: a template instantiated by an `Accept=yes` socket, a
   `.path`, a udev rule, `systemd-coredump`, a timer's oneshot, or
   `systemd-run`.
2. **An owner:** it stops when whatever it serves goes away
   (`BindsTo=`/`PartOf=` the session or the triggering unit), so a
   restart of that thing can't leave it behind.
3. **A loud end:** reaching the deadline is a failure (`systemctl --user
   --failed`, the journal), not a silent kill, so a recurring timeout gets
   seen and fixed.
4. **Exceptions are written down,** in the unit's drop-in, with the reason
   (for example a unit that runs a dialog the user may leave open).

Long-lived services (the session's own daemons, `swap-watchdog`) aren't
covered: they're meant to run, and `Restart=` handles them.

## Plan

### 1. Fix DrKonqi's launcher now (overlay drop-in)

`overlay/usr/lib/systemd/user/drkonqi-coredump-launcher@.service.d/50-quine-bounded.conf`:

```ini
# PROPOSALS/NO_ORPHANED_UNITS.md: the launcher waits for
# drkonqi-coredump-processor's handoff with no deadline; when the processor
# dies (its RuntimeMaxSec is 5 min), the launcher stays forever and holds one
# of the socket's 16 connections. Once 16 are stuck, crash reporting stops.
[Unit]
BindsTo=graphical-session.target

[Service]
RuntimeMaxSec=12h
```

Why 12 hours and not 5 minutes: the launcher also **runs DrKonqi's dialog
as its child** (`strings` shows it starting `drkonqi-coredump-gui`), and a
crash dialog left open over lunch shouldn't vanish. 12 hours still clears
a storm's orphans the same day, long before 16 of them can pile up in a
normal session. The precise fix is step 2.

### 2. Fix it upstream (plasma-drkonqi)

In `drkonqi-coredump-launcher`, give the wait for the processor's handoff
its own timeout, matching the processor's 5 minutes, and exit cleanly when
it fires. A launcher then lives for its dialog, or for at most 5 minutes
without one. Carry it as a patch (like `admin-auth/`: Fedora's source RPM
rebuilt with our patch, release `.quine`) until KDE takes it, and then
drop step 1's `RuntimeMaxSec` back to the dialog-only case or remove it.
File it at bugs.kde.org with this storm as the reproducer (kill a
processor instance while its launcher waits).

### 3. Enforce the policy in the build

A check in the Containerfile's last stage (`overlay/usr/libexec/quine-linux/
check-bounded-units`, run at build time, failing the build):

- list every per-event unit in the image, system and user: templates
  whose sockets have `Accept=yes`, units started by `.path` units, udev
  `SYSTEMD_WANTS`, and `systemd-coredump@`'s `WantedBy`;
- for each, resolve its effective settings with drop-ins
  (`systemd-analyze cat-config`, or `systemctl show -p RuntimeMaxUSec`
  against the image's unit paths);
- fail on any with neither `RuntimeMaxSec` nor an entry in an allowlist
  (`overlay/usr/share/quine-linux/bounded-units.allow`, each line a unit
  name and the reason).

A new upstream unit that breaks the policy then stops the build with its
name, rather than turning up as an orphan on someone's machine.

### 4. A safety net that reports, not kills

A user timer, hourly: list running instances of template units started more
than their expected life ago (`ActiveEnterTimestamp`), and report them once
(a notification and the journal), naming the unit and this proposal. It
doesn't stop them, since killing is the units' own job (steps 1–3), but it
catches what the build check can't see (units started with `systemd-run`,
or a deadline set too generously).

## Clearing it by hand meanwhile

```sh
systemctl --user stop 'drkonqi-coredump-launcher@*'   # frees the socket
systemctl --user show drkonqi-coredump-launcher.socket -p NConnections -p NRefused
```

The crash dumps stay (`coredumpctl list`); only the waiting launchers go.

## Open questions

- Is 12 hours right for step 1, or should an open dialog keep a launcher
  alive however long (then step 2 is the only real fix, and step 1 waits
  for it)?
- Should the safety net in step 4 also cover system units, or only the
  user session?
- The crash storm itself (Spectacle aborting while KWin segfaulted) is a
  separate bug to chase from the saved dumps.
