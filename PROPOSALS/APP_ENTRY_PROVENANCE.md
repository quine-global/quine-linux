# Proposal: record how each user app entry was made

Status: **proposed, not implemented**. Written 2026-12-06.

## Problem

A menu entry in `~/.local/share/applications` (`XDG_DATA_HOME`) hides every
entry with the same desktop file ID in `XDG_DATA_DIRS`, including
quine-app-updates' launchers (README "App updates on launch"). Once one is
there, the menu tree's name and the update-on-launch wrapper are both gone
for that app, and nothing says where it came from.

On 2026-12-06, after the iMac switched from Aurora to Quine, Bazaar was still
"Bazaar" in the menu, not "Central Package". The cause was
`~/.local/share/applications/io.github.kolunmi.Bazaar.desktop`: a full copy
of an older Flatpak export of Bazaar's entry, executable, created
2026-09-29 03:41:50 AKDT, with `mimeinfo.cache` in the same directory created
56 ms later (making Bazaar the handler for `flatpak:`, `appstream:` and
`.flatpakref`). Nothing could say what made it:

- the journal has no boot covering that time;
- shell history, Plasma's config and Claude Code transcripts don't mention
  the file;
- the file itself only has times and a mode.

So the cause is still a guess (something that registered Bazaar as a URL
handler, a menu editor, or a restore from another machine).

## Goal

Every file created, replaced, written or chmod'ed in a user's app entry
directories leaves a record of **how**: the program, its full command line,
its PID and parent PID, the login user, the systemd unit (which says which
app it was) when it can still be read, the operation, and the time. The
record should be found two ways: next to the file, and in the journal.

Directories, per user (resolved with `realpath`, so `/var/home/...`):

- `~/.local/share/applications`: entries that hide the image's and
  Flatpak's.
- `~/.config/menus`: KDE menu editor overrides
  (`applications-kmenuedit.menu`), which can move or hide apps against the
  menu tree.

## Plan

### 1. Kernel audit watches, added at login

auditd is already in the image and enabled (Aurora's). The kernel's audit
records the writing process when the system call happens, so a `cp` that
exits right away is still recorded, and nothing waits on us.

A drop-in, `overlay/usr/lib/systemd/system/user@.service.d/quine-app-entry-audit.conf`:

```ini
[Service]
ExecStartPre=+/usr/libexec/quine-linux/app-entry-audit %i
```

`app-entry-audit <uid>`, as root, at each login:

1. Creates the two directories if missing, **as the user**
   (`runuser -u <user> -- mkdir -p`): an audit directory watch needs the
   path to exist.
2. Marks files that are already there (step 3), before any rule exists, so
   marking them isn't recorded as a change.
3. Adds, if not already loaded (`auditctl -l`):
   `-w <dir>/ -p wa -k quine-app-entry` for each directory.
4. Writes the same rules to `/etc/audit/rules.d/60-quine-app-entry.rules`,
   so `augenrules --load` (which starts with `-D`) or an auditd restart
   doesn't drop them.

`-p wa` covers creating, renaming in, writing, and attribute changes (the
executable bit that the Bazaar copy had). The directories are small and
rarely written, so the extra audit records cost almost nothing.

### 2. An auditd plugin that writes the record

`overlay/etc/audit/plugins.d/quine-app-entry.conf`:

```
active = yes
direction = out
path = /usr/libexec/quine-linux/app-entry-trace
type = always
format = string
```

`app-entry-trace` (on the image's Python venv, `/usr/lib/quine-linux/python`)
reads records from stdin, groups them by event serial (`msg=audit(t:serial)`)
until `EOE` or 0.5 s, and handles events with `key="quine-app-entry"`:

- From `SYSCALL`: `exe`, `comm`, `pid`, `ppid`, `auid`, `uid`, `syscall`.
  From `PROCTITLE`: the full command line (hex with NUL separators).
  From `PATH`: each `name` and its `nametype` (`CREATE`, `DELETE`, `NORMAL`),
  relative names joined to `CWD`. Values that are hex rather than quoted
  (names with spaces) are decoded.
- At once, while they may still be running: `/proc/<pid>/cgroup` and
  `/proc/<ppid>/{cgroup,cmdline}`. The unit name says which app:
  `app-flatpak-io.github.kolunmi.Bazaar-….scope`,
  `app-org.kde.kmenuedit@….service`, a terminal's scope.
- It writes:
  - **xattr** `user.quine.origin` on the file (JSON) for the first `CREATE`,
    and `user.quine.last-change` for later writes, renames and chmods. It
    stays with the file: `getfattr -d -m user.quine <file>`.
  - **journal**: one message per change, identifier `quine-app-entry`,
    with the same fields (`journalctl -t quine-app-entry`).
- It ignores events from its own PID: its `setxattr` matches the `a` in
  `-p wa`.

The plugin has to empty stdin quickly (auditd-plugins(5)), so the `/proc`
reads and xattr writes run off a queue in a second thread.

### 3. Files that predate it

Step 1.2 sets `user.quine.origin` to
`{"op": "present-before-tracing", "first_seen": …, "mtime": …, "mode": …}`
on any file in those directories without one. With that, "no record" only
means the file was added while tracing wasn't running.

### 4. A way to read it

`quine-app-updates origins` (or a separate `quine-app-entries`) lists each
file in those directories with:

- its origin and last change;
- whether it **hides** another entry: the same ID in Flatpak's exports, the
  image, or quine-app-updates' launchers. That's the case that broke
  Bazaar's name.

This goes well with letting `sync-launchers --user` take over user copies of
Flatpak entries (the fix for the Bazaar case itself, proposed separately):
it would set `user.quine.last-change` when it rewrites one.

## Testing

Audit needs a real kernel and auditd, so this is a VM test
(`docs/VM_TEST.md`), not a Dagger container test. Run each of these, then
check the xattr and the journal:

- `cp` of a Flatpak export into `~/.local/share/applications`;
- `xdg-desktop-menu install` (copy, then `update-desktop-database`);
- KDE's menu editor (`kmenuedit`), changing and hiding an app;
- a write to a temporary file followed by a rename onto the final name;
- `chmod +x` on an entry;
- a file name with a space (hex-encoded `PATH name`);
- `augenrules --load` and an auditd restart, then a new change: still
  recorded;
- a new user's first login.

The Dagger CI can still unit-test the parser and grouping against recorded
`format = string` output.

## Open questions

- **SELinux.** auditd starts plugins in its own domain (`auditd_t`).
  Fedora's policy may not let that domain read other processes' `/proc` or
  set xattrs on `user_home_t` files. Check on the VM first. If it's denied,
  the plugin only forwards records to a socket, and a separate
  `quine-app-entry-trace.service` (labeled `bin_t`, so
  `unconfined_service_t`) does the `/proc` reads and xattr writes. A local
  policy module is the other option.
- **What's lost.** An xattr doesn't survive copying the file elsewhere
  without `-X`/`--preserve=xattr`; the journal copy does. A file restored
  from backup shows the restore tool as its maker, which is accurate but
  isn't the original cause. The parent chain beyond `ppid` is lost if the
  parent has already exited.
- **Privacy.** Command lines go into the system journal, which `wheel`
  can read. They're the commands that changed the user's own menu, which
  seems fine, but it's worth noting in the README.
- **Wider scope.** The same mechanism could cover `~/.config/autostart`,
  `~/.config/mimeapps.list`, and `/usr/local/share/applications`
  (`/var/usrlocal`). It's left out for now. `mimeapps.list` matters too
  (it decides default apps) but is written by many things all the time.

## Alternatives considered

- **inotify / a systemd `.path` unit**: knows that a file changed, not
  which process changed it.
- **fanotify**: reports the PID, but by the time the event is read a short
  `cp` has exited and `/proc` is gone. The permission events that would
  hold the writer also block every **read** of these directories, which
  Plasma does constantly; a stuck listener would freeze the menu.
- **eBPF (bpftrace)**: works, but means a new daemon and toolchain in the
  image for what audit already does.
- **Marking entries from `sync-launchers`**: it only runs when Flatpak's
  exports change, so it would see a new file later, without the process
  that made it.
