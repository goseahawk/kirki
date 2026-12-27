pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import "kconfig.js" as KConfig
import "appstyles.js" as Styles

// Kirkshell's look for apps that don't get all of it from KDE's settings:
// colors for GNOME-style apps, which follow a switch between light and dark
// while open; window buttons like Kirkshell's for those and GTK apps; and a
// light and a dark theme for Kate's editor and KWrite, which pick the one
// that suits the colors by themselves. Written whenever the colors change
// (appstyles.js); bin/kirkshell-gtk has GTK apps read their part while
// Kirkshell runs.
Singleton {
    id: root

    readonly property string home: Quickshell.shellDir.replace(/\/[^\/]+\/?$/, "")
    readonly property string gtk3: Theme.configHome + "/gtk-3.0"

    // Called once the shell has started
    function start() {
        update.restart();
    }

    Connections {
        target: Theme
        function onSchemeChanged() { update.restart(); }
    }

    // (new colors come as two or three changes right after each other)
    Timer {
        id: update
        interval: 500
        onTriggered: root.sync()
    }

    property bool busy: false
    property bool again: false

    function sync() {
        if (busy) {
            again = true;
            return;
        }
        busy = true;
        reader.running = true;
    }

    function finish() {
        busy = false;
        if (again) {
            again = false;
            sync();
        }
    }

    // The files written here, in the order of write()
    readonly property string files:
        't=$d/org.kde.syntax-highlighting/themes; ' +
        'files=("$c/gtk-3.0/kirkshell.css" "$c/gtk-4.0/kirkshell.css" "$t/kirkshell-light.theme" "$t/kirkshell-dark.theme"); '

    // kdeglobals (the system's, then yours), what was written last time, and
    // the color schemes of light and dark mode, with their names
    Process {
        id: reader
        command: ["bash", "-c", KConfig.READ + root.files +
            'for f in /etc/xdg/kdeglobals "$c/kdeglobals" "${files[@]}"; do show "$f"; printf "\\036"; done; ' +
            'scheme() { for id in $1; do for dir in "${dirs[@]}"; do f=$dir/color-schemes/$id.colors; ' +
            'if [ -f "$f" ]; then printf "%s\\n" "$id"; show "$f"; return; fi; done; done; }; ' +
            'scheme "$1"; printf "\\036"; scheme "$2"',
            "bash", Appearance.lightSchemes.join(" "), Appearance.darkSchemes.join(" ")]
        stdout: StdioCollector {
            onStreamFinished: root.compare(text)
        }
    }

    function compare(text) {
        const parts = text.split("\x1e");
        if (parts.length < 8) {
            finish();
            return;
        }
        // The mode in use has the colors there are; the other one those that
        // Kirkshell Settings > Appearance would switch to
        const now = Styles.colors(parts[0] + "\n" + parts[1]);
        const modes = [now];
        const other = now.dark ? parts[6] : parts[7];
        const end = other.indexOf("\n");
        if (end > 0) {
            const id = other.slice(0, end);
            modes.push(Styles.colors(KConfig.applyScheme(parts[1], other.slice(end + 1), id, Appearance.modeAccent(id), "", true)));
        }
        const theme = dark => modes.filter(c => c.dark === dark).map(Styles.editorTheme)[0] || "";
        const wanted = [Styles.gtk3(home + "/share/gtk"), Styles.gtk4(modes, home + "/share/gtk"), theme(false), theme(true)];
        const changed = wanted.map((w, i) => w === parts[2 + i] ? "" : w);
        if (changed.every(w => w === "")) {
            done();
            return;
        }
        writer.command = ["bash", "-c", KConfig.READ + root.files +
            'for f in "${files[@]}"; do if [ -n "$1" ]; then ' +
            'mkdir -p "${f%/*}" && printf "%s" "$1" > "$f.kirkshell" && mv -f "$f.kirkshell" "$f" || exit 1; fi; shift; done',
            "bash"].concat(changed);
        writer.running = true;
    }

    // The files are as they should be
    function done() {
        written = true;
        settle.restart();
        finish();
    }

    Process {
        id: writer
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "") console.warn("AppStyles:", text.trim())
        }
        onExited: root.done()
    }

    // KDE's helper for GTK apps writes its own window buttons, and on which
    // side they are, as it starts, and the buttons again with each change of
    // the colors. Kirkshell's go back in right after that.
    property bool written: false

    component Watch: FileView {
        watchChanges: true
        printErrors: false
        onFileChanged: settle.restart()
    }
    Watch { path: root.written ? root.gtk3 + "/window_decorations.css" : "" }
    Watch { path: root.written ? root.gtk3 + "/settings.ini" : "" }

    Timer {
        id: settle
        interval: 300
        onTriggered: {
            if (applier.running) restart();
            else applier.running = true;
        }
    }

    Process {
        id: applier
        command: [root.home + "/bin/kirkshell-gtk", "on"]
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "") console.warn("AppStyles:", text.trim())
        }
    }
}
