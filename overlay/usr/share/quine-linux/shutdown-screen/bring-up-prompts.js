// Loaded into KWin by shutdown-screen for a logout (README "The shutdown
// screen"): what apps ask while closing ("Save changes?") comes up above
// the dimmed screen instead of hiding behind it.
//
// It asks shutdown-screen (org.quine.ShutdownScreen Phase) every half
// second how far the logout is:
//   "logout"   windows that appear (an app's dialog) come up;
//   "closing"  KWin asked the windows to close a few seconds ago: those
//              still open come up too, since an app can ask inside its own
//              window (Firefox, libadwaita apps);
//   "idle", or no answer for a few seconds: the logout was cancelled (or
//              shutdown-screen is gone). The windows go back to how they
//              were (keep-above), and the script stops.
"use strict";

// Windows brought up: [{window, keepAbove}], keepAbove as it was before.
const raised = [];
let phase = "logout";
// Polls without an answer since the last one (KWin calls back on answers only).
let unanswered = 0;

const poll = new QTimer();
poll.interval = 500;

function isAppWindow(w) {
    return w && w.managed && !w.deleted && (w.normalWindow || w.dialog || w.utility);
}

function bringUp(w) {
    if (phase === "idle" || !isAppWindow(w)) {
        return;
    }
    if (!raised.some(r => r.window === w)) {
        raised.push({ window: w, keepAbove: w.keepAbove });
    }
    w.minimized = false;
    w.keepAbove = true;
    workspace.raiseWindow(w);
    workspace.activeWindow = w;
}

function onWindowAdded(w) {
    bringUp(w);
}

function onWindowRemoved(w) {
    const i = raised.findIndex(r => r.window === w);
    if (i >= 0) {
        raised.splice(i, 1);
    }
}

function stop() {
    phase = "idle";
    poll.stop();
    workspace.windowAdded.disconnect(onWindowAdded);
    workspace.windowRemoved.disconnect(onWindowRemoved);
    for (const r of raised) {
        r.window.keepAbove = r.keepAbove;
    }
    raised.length = 0;
}

poll.timeout.connect(() => {
    if (++unanswered > 6) {
        stop();
        return;
    }
    callDBus("org.quine.ShutdownScreen", "/ShutdownScreen", "org.quine.ShutdownScreen", "Phase",
        (answer) => {
            unanswered = 0;
            if (phase === "idle") {
                return;
            }
            if (answer === "closing" && phase !== "closing") {
                phase = "closing";
                // Bottom to top, so they keep their order among themselves.
                // Not windows kept out of the taskbar on purpose (Force Quit
                // Monitor, minimized); their dialogs, which can be, yes.
                for (const w of workspace.stackingOrder) {
                    if (!w.skipTaskbar || w.transient) {
                        bringUp(w);
                    }
                }
            } else if (answer !== "logout" && answer !== "closing") {
                stop();
            }
        });
});

workspace.windowAdded.connect(onWindowAdded);
workspace.windowRemoved.connect(onWindowRemoved);
poll.start();
