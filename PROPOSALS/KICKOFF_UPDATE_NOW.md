# Proposal: Kickoff's "Update Now" opens quine-update, not `ujust update`; no nightly update

Status: **implemented** 2026-12-07, with one change: quine-update is now a
window (Kirigami, Python on PyQt6 against the image's Qt), not a terminal
menu, and the bar runs `quine-update --update-now`, which opens it and
starts the update (the "second step" below), via
`kstart --desktopfile com.quineglobal.SystemUpdate`. Its desktop file is
`com.quineglobal.SystemUpdate.desktop` (was `quine-update.desktop`).
Written 2026-12-07.

Two changes: the update bar's button goes through quine-update (below), and
the system updates only when someone asks it to, not every night
([No nightly update](#no-nightly-update)).

## Problem

Kickoff's update bar ("A system update is available", README "Kickoff")
has an **Update Now** button. In our plasma-desktop fork
(quine-global/plasma-desktop, branch `quine-v6.8.4`,
`applets/kickoff/UpdateBar.qml`) it runs:

```qml
// Aurora's System Update: `ujust update` in a terminal.
onTriggered: {
    executable.connectSource("kioclient exec /usr/share/applications/dev.getaurora.system-update.desktop")
```

That desktop file is `Exec=/usr/bin/ujust update`, `Terminal=true`. But the
image has its own System Update, `quine-update`
(`overlay/usr/share/applications/quine-update.desktop`), and the
`Containerfile` hides Aurora's entry (`NoDisplay=true`) so that only ours is
offered. The bar is the one place that still opens Aurora's.

It matters beyond the look. `ujust update` doesn't go through
`uupd.service`: unless uupd is already running, it runs
`sudo bootc upgrade` (or `rpm-ostree upgrade`), then `flatpak update` and
`brew upgrade`, itself. So an update from the bar skips everything
quine-linux hangs on uupd.service
(`overlay/usr/lib/systemd/system/uupd.service.d/60-quine-graceful.conf`):

- `ExecCondition=update-skip-rejected`: an image the user rolled back from
  is installed again;
- `OnFailure=quine-update-failed.service`: a failure isn't recorded in
  `last-update-failure.json`, so the bar and quine-update never show it;
- quine-update's view of the run (uupd's log as it goes) and its
  "Roll back" afterwards.

It also asks for a sudo password in a terminal, where quine-update asks
through polkit.

## Change

In the fork's `applets/kickoff/UpdateBar.qml`, launch our entry instead:

```qml
// Quine Linux's System Update: quine-update in a terminal
// (quine-linux's overlay/usr/bin/quine-update), which starts uupd.service
// and shows it as it runs.
onTriggered: {
    executable.connectSource("kioclient exec /usr/share/applications/quine-update.desktop")
    kickoff.expanded = false
}
```

Make the change on the branch the image builds now (`quine-v<Plasma
version>`, `Containerfile`'s `kickoff-builder` stage), and in whatever the
fork's rebase workflow carries forward to the next Plasma version, so it
isn't lost at the next rebase.

quine-update opens on its menu, not straight into the update. That is one
more step (its "Update now"), but the same menu the start menu's System
Update opens, with the status and the log in one place. If the bar should
go straight into the update, add an argument to quine-update (e.g.
`quine-update --update-now`) that runs its "Update now" and then shows the
menu, and an `Actions=` entry in its desktop file for the bar to launch;
that's a second step, not needed for this fix.

## No nightly update

### Problem

Aurora's `uupd.timer` runs `uupd.service` every night at 04:00 (within
15 minutes, `Persistent=true`, so it catches up after a night off or
asleep). It's enabled by Aurora's preset
(`/usr/lib/systemd/system-preset/89-aurora.preset`: `enable uupd.timer`).
Each run downloads and stages a new system image, updates Flatpaks, Homebrew
and distroboxes, and the next restart is into the new version, whether or
not anyone chose to update. Most of quine-linux's update machinery exists to
soften that: `update-confirm`'s "Is everything working?", `update-rollback`,
`update-skip-rejected`.

With the update bar (`quine-update-check.timer`, every 4 hours) and
quine-update, the user already sees when an update is out and can start it.
Updates can be the user's decision.

### Change

A drop-in in the overlay that keeps the timer from firing unless asked,
`overlay/usr/lib/systemd/system/uupd.timer.d/50-quine-on-request.conf`:

```ini
# Quine Linux updates when you ask (System Update, or Kickoff's update bar),
# not every night. To have Aurora's nightly update back:
#   sudo mkdir -p /etc/quine-linux && sudo touch /etc/quine-linux/nightly-updates
#   sudo systemctl start uupd.timer    (or restart)
[Unit]
ConditionPathExists=/etc/quine-linux/nightly-updates
```

Why a condition in `/usr` rather than `systemctl disable uupd.timer` in the
`Containerfile` or a `disable uupd.timer` preset:

- Presets only apply on a new install (or `systemctl preset`), and the
  enable symlink on an installed machine lives in its own `/etc`. Whether a
  new image's `/etc` removing it reaches existing machines depends on
  ostree's `/etc` merge; a drop-in in `/usr` reaches every machine with the
  next image, for sure.
- The timer stays enabled, so turning nightly updates back on is one file
  in `/etc` and needs no new image. A timer's condition is checked when the
  timer starts (at boot), not each time it elapses: with the file missing,
  the timer is skipped at boot, not failed, and never fires; after adding
  the file, it fires from the next boot (or `systemctl start uupd.timer`).

`uupd.service` itself is untouched, so quine-update's **Update now**
(`systemctl start uupd.service`) and, after the change above, the bar's
**Update Now** keep working, with `update-skip-rejected` and
`update-failed` as before.

### What changes for users

- The system image only changes when someone runs System Update. Security
  fixes wait for that, so the update bar is now the only reminder: keep it,
  and consider a notification after an update has been available for some
  days (`update-check` knows `new.timestamp`).
- Flatpak, Homebrew and distrobox updates stop being nightly as well, since
  uupd does them all in one run. Apps that update on launch
  (`quine-app-updates`, README "App updates on launch") still do; anything
  else waits for System Update.
- `update-confirm` and `update-rollback` still matter (an update the user
  started can still go wrong); `update-skip-rejected` matters less, as a
  user who rolled back is unlikely to start the same update again, but it
  costs nothing to keep.
- The README's "Graceful updates" and "System Update" sections describe the
  nightly update; they need rewording to say it's off, and how to turn it
  back on.

### Checks

- On a build with the drop-in, after boot: `systemctl status uupd.timer`
  says inactive with the condition unmet, `systemctl list-timers` doesn't
  list it, and no uupd run shows in `journalctl -u uupd.service`.
- `touch /etc/quine-linux/nightly-updates` then
  `systemctl start uupd.timer`: the timer is listed, and runs uupd at
  04:00.
- quine-update's **Update now** still starts `uupd.service`.

## Checks (Update Now)

- On a build with the change, with `update-status.json` saying
  `"available"`: Update Now opens a terminal with quine-update, and its
  "Update now" starts `uupd.service` (`systemctl status uupd.service`).
- `grep -r dev.getaurora.system-update` over the fork's applets finds
  nothing.
- The "staged" state's **Restart** is unchanged (`requestReboot()`).
