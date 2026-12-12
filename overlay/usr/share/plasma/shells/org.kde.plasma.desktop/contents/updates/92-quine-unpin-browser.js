// Unpins the default browser (Firefox; Aurora's "preferred://browser"
// launcher) from the taskbar of users whose panel was made with it: Falkon
// takes its place (Containerfile, "Falkon on the taskbar"). Runs after
// 91-quine-pin-falkon.js, which places Falkon next to it. Plasma runs each
// update script once per user, so pinning it back afterwards sticks.
for (const panel of panels()) {
    for (const widget of panel.widgets()) {
        if (widget.type !== "org.kde.plasma.icontasks" && widget.type !== "org.kde.plasma.taskmanager") {
            continue;
        }
        widget.currentConfigGroup = ["General"];
        const launchers = widget.readConfig("launchers").toString().split(",").filter(l => l !== "");
        if (!launchers.includes("preferred://browser")) {
            continue;
        }
        widget.writeConfig("launchers", launchers.filter(l => l !== "preferred://browser"));
        widget.reloadConfig();
    }
}
