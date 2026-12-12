// No edit mode (README, "The taskbar"): panels sit flush at the screen edge
// (no floating) and the shell is locked, which makes Plasma refuse edit mode
// and hide Add Widgets, Add Panel and Remove (Corona::setEditMode,
// Containment/Applet actions). System Settings' Taskbar page (taskbar/)
// makes those changes instead, unlocking the shell only while it does.
// Pinning apps to the taskbar still works: the task manager only blocks it
// under the kiosk lock, which we can't use, because that lock also refuses
// the D-Bus scripts the Taskbar page relies on (ShellCorona::evaluateScript).
//
// Runs once per user, new users too (after the default layout). Plasma's
// own unlock_widgets.js would undo the lock, so the Containerfile removes it.
for (const panel of panels()) {
    panel.floating = false;
    panel.floatingApplets = false;
}

// Right-click menus (they take effect from the next login).
// [ActionPlugins][<containment type>]: 0 is the desktop, 1 panels. A type
// with no group gets the shell's defaults (the Containerfile points the
// panel's at our menu); one with a group gets only what's in it.
const actions = ConfigFile("plasma-org.kde.plasma.desktop-appletsrc", "ActionPlugins");

// Panels: our menu (com.quineglobal.taskbarmenu: Taskbar Settings…) instead of
// Plasma's, whose Enter Edit Mode and Add Widgets lead to edit mode.
const panelActions = ConfigFile(actions, "1");
if (panelActions.keyList.length > 0) {
    panelActions.writeEntry("RightButton;NoModifier", "com.quineglobal.taskbarmenu");
}

// The desktop: Plasma's menu, without the Enter Edit Mode it would show
// greyed out. Its group is filled in with the shell's defaults first if
// it's empty, since writing the menu's settings into it creates it.
const desktopActions = ConfigFile(actions, "0");
if (desktopActions.keyList.length === 0) {
    desktopActions.writeEntry("RightButton;NoModifier", "org.kde.contextmenu");
    desktopActions.writeEntry("MiddleButton;NoModifier", "org.kde.paste");
}
if (desktopActions.readEntry("RightButton;NoModifier") === "org.kde.contextmenu") {
    ConfigFile(desktopActions, "RightButton;NoModifier").writeEntry("desktop edit mode", false);
}

// The scripting API's `locked` global has no setter (ScriptEngine's
// __proto__); Plasma's own unlock_widgets.js sets it this way.
__AppInterface.locked = true;
