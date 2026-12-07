# Proposal: Kickoff's "Update Now" opens quine-update, not `ujust update`

Status: **proposed, not implemented**. Written 2026-12-07.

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

## Checks

- On a build with the change, with `update-status.json` saying
  `"available"`: Update Now opens a terminal with quine-update, and its
  "Update now" starts `uupd.service` (`systemctl status uupd.service`).
- `grep -r dev.getaurora.system-update` over the fork's applets finds
  nothing.
- The "staged" state's **Restart** is unchanged (`requestReboot()`).
