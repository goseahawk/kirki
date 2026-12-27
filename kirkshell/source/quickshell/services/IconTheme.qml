pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Conflux, the icons Kirkshell comes with (by MoshiurRahmanAdib). Its folders
// are in the accent color. Apps only look at their icons again when the icon
// theme's name changes, so there is one for each color, in light and dark
// (bin/kirkshell-icons makes them), and this sets the right one whenever the
// colors change.
Singleton {
    id: root

    // What their names start with, and the name for all of them
    readonly property string conflux: Icons.conflux
    readonly property string current: Theme.value("Icons", "Theme", "")
    readonly property bool used: current.startsWith(conflux)

    readonly property string tool: Quickshell.shellDir + "/../bin/kirkshell-icons"

    // The mode and color to have it in
    readonly property var wanted: [Theme.dark ? "dark" : "light", String(Theme.accent)]

    // Called once the shell has started
    function start() {
        update.restart();
    }

    onWantedChanged: update.restart()
    onUsedChanged: update.restart()

    // (new colors come as two or three changes right after each other)
    Timer {
        id: update
        interval: 150
        onTriggered: {
            if (!root.used) Icons.folders = "";
            else if (maker.running) maker.again = true;
            else root.make(false);
        }
    }

    // Kirkshell Settings > Appearance: use Conflux, getting it first if it
    // isn't there (the installer couldn't get it, say)
    property bool getting: false
    // Why that didn't work, if it didn't
    property string problem: ""
    function use() {
        if (maker.running) return;
        getting = true;
        problem = "";
        make(true);
    }

    function make(get) {
        maker.command = ["sh", "-c", 'if [ "$1" = true ] && ! "$2" get; then echo offline; else exec "$2" theme "$3" "$4"; fi',
                         "sh", String(get), tool].concat(wanted);
        maker.running = true;
    }

    // It prints the icon theme's name
    Process {
        id: maker
        property bool again: false
        stdout: StdioCollector {
            onStreamFinished: root.done(text.trim())
        }
    }

    function done(name) {
        const chosen = getting;
        getting = false;
        if (name.startsWith(conflux)) {
            Icons.readNames();
            Icons.folders = "file://" + Icons.home + "/" + name + "/places/scalable/";
            if ((used || chosen) && name !== current) Appearance.setIconTheme(name);
        } else if (chosen) {
            problem = name === "offline" ? "Could not get the Conflux icons. Check that this computer is online, then try again."
                                         : "Could not set up the Conflux icons.";
        }
        if (maker.again) update.restart();
        maker.again = false;
    }
}
