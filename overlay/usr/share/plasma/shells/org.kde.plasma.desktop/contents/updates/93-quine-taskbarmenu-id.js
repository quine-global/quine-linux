// The taskbar's right-click menu was org.quine.taskbarmenu; it's
// com.quineglobal.taskbarmenu now. Users whose config names the old one
// (92-quine-taskbar-locked.js wrote it) get the new one, or their panels'
// right-click menu wouldn't load. Runs once per user.
const panelActions = ConfigFile(ConfigFile("plasma-org.kde.plasma.desktop-appletsrc", "ActionPlugins"), "1");
if (panelActions.readEntry("RightButton;NoModifier") === "org.quine.taskbarmenu") {
    panelActions.writeEntry("RightButton;NoModifier", "com.quineglobal.taskbarmenu");
}
