pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Installed applications: the launcher's list, search, favorites and
// starting apps.
Singleton {
    id: root

    // Desktop entry ids hidden because they are meant for other desktops
    property var showIn: ({})
    // What else the desktop files say, by entry id: the kinds of file an
    // app opens ({ mimes, pref }), and for a terminal how to run a command
    // in it ({ termArg })
    property var info: ({})
    // The desktop file of each entry id (for dragging apps out of the launcher)
    property var files: ({})
    property int revision: 0

    // We run KDE apps and Hyprland, so entries for either are shown
    readonly property var desktops: ["KDE", "Hyprland"]
    // Hidden too: what Kirkshell needs installed, but does the work of itself
    // (qt6ct's window: Kirkshell Settings > Appearance, CUPS's web page: Printers)
    readonly property var replaced: ["qt6ct", "cups", "timeshift-gtk"]   // kirkus: and Timeshift (its Snapshots page)

    readonly property var all: {
        revision;
        const list = DesktopEntries.applications.values.filter(e => root.visible(e));
        list.sort((a, b) => a.name.localeCompare(b.name));
        return list;
    }

    function visible(entry) {
        if (!entry || replaced.includes(entry.id)) return false;
        const rule = showIn[entry.id];
        if (!rule) return true;
        if (rule.only && !rule.only.some(d => desktops.includes(d))) return false;
        if (rule.not && rule.not.some(d => desktops.includes(d))) return false;
        return true;
    }

    // "preferred://browser" and friends, or a desktop file name, to an entry
    function resolve(id) {
        if (!id) return null;
        if (id === "preferred://browser") id = DefaultApps.currentId("browser") || "firefox.desktop";
        else if (id === "preferred://filemanager") id = DefaultApps.currentId("files") || "org.kde.dolphin.desktop";
        const bare = id.replace(/\.desktop$/, "");
        return DesktopEntries.byId(bare) || DesktopEntries.byId(id) || null;
    }

    function idOf(entry) {
        return entry ? entry.id.replace(/\.desktop$/, "") + ".desktop" : "";
    }

    // The desktop file of an app ("" if not known)
    function fileOf(entry) {
        return entry ? files[entry.id.replace(/\.desktop$/, "")] || "" : "";
    }

    // The app a desktop file is for (a path or a file:// address), if it
    // is installed
    function entryOfFile(file) {
        let path = String(file);
        if (path.startsWith("file://")) path = decodeURIComponent(path.slice(7));
        if (!path.endsWith(".desktop")) return null;
        const i = path.lastIndexOf("/applications/");
        const id = i >= 0 ? path.slice(i + 14).replace(/\//g, "-") : path.split("/").pop();
        return resolve(id);
    }

    function launch(entry) {
        if (!entry) return;
        if (entry.runInTerminal) {
            // in the terminal chosen in Kirkshell Settings
            Quickshell.execDetached([Quickshell.shellDir + "/../bin/kirkshell", "terminal"].concat(entry.command));
        } else {
            entry.execute();
        }
        const counts = Object.assign({}, Settings.launchCounts);
        counts[entry.id] = (counts[entry.id] || 0) + 1;
        Settings.launchCounts = counts;
    }

    function isFavorite(entry) {
        return Settings.favorites.some(f => { const r = resolve(f); return r && r.id === entry.id; });
    }

    function toggleFavorite(entry) {
        const list = Settings.favorites.filter(f => { const r = resolve(f); return !(r && r.id === entry.id); });
        if (list.length === Settings.favorites.length) list.push(idOf(entry));
        Settings.favorites = list;
    }

    function isPinned(entry) {
        return Settings.pinned.some(f => { const r = resolve(f); return r && r.id === entry.id; });
    }

    function togglePinned(entry) {
        const list = Settings.pinned.filter(f => { const r = resolve(f); return !(r && r.id === entry.id); });
        if (list.length === Settings.pinned.length) list.push(idOf(entry));
        Settings.pinned = list;
    }

    // Plasma's application categories
    readonly property var categories: [
        { name: "Development", icon: "applications-development", match: ["Development"] },
        { name: "Education", icon: "applications-education", match: ["Education"] },
        { name: "Games", icon: "applications-games", match: ["Game"] },
        { name: "Graphics", icon: "applications-graphics", match: ["Graphics"] },
        { name: "Internet", icon: "applications-internet", match: ["Network"] },
        { name: "Multimedia", icon: "applications-multimedia", match: ["AudioVideo", "Audio", "Video"] },
        { name: "Office", icon: "applications-office", match: ["Office"] },
        { name: "Science & Math", icon: "applications-science", match: ["Science"] },
        { name: "Settings", icon: "preferences-system", match: ["Settings"] },
        { name: "System", icon: "applications-system", match: ["System"] },
        { name: "Utilities", icon: "applications-utilities", match: ["Utility"] }
    ]

    function categoryOf(entry) {
        const cats = entry.categories || [];
        for (let i = 0; i < categories.length; i++)
            if (categories[i].match.some(m => cats.includes(m))) return categories[i].name;
        return "Lost & Found";
    }

    function inCategory(name) {
        return all.filter(e => categoryOf(e) === name);
    }

    // Search like KRunner: name first, then generic name, keywords, comment
    function search(text) {
        const q = text.trim().toLowerCase();
        if (q === "") return [];
        const words = q.split(/\s+/);
        const scored = [];
        for (const a of searchable()) {
            let score = 0;
            let ok = true;
            for (const w of words) {
                let s = 0;
                if (a.name.startsWith(w)) s = 100;
                else if (a.nameWords.some(p => p.startsWith(w))) s = 80;
                else if (a.name.includes(w)) s = 60;
                else if (a.exec.startsWith(w)) s = 50;
                else if (a.generic.includes(w)) s = 40;
                else if (a.keys.includes(w)) s = 30;
                else if (a.comment.includes(w)) s = 10;
                if (s === 0) { ok = false; break; }
                score += s;
            }
            if (!ok) continue;
            score += Math.min(40, (Settings.launchCounts[a.id] || 0) * 4);
            scored.push({ app: a, score: score });
        }
        // (apps are in the order of their names)
        scored.sort((a, b) => b.score - a.score || a.app.place - b.app.place);
        return scored.slice(0, 40).map(s => s.app.entry);
    }

    // What apps are found by. Reading it takes longer than searching it, so
    // it is only read again when there are other apps.
    readonly property var found: ({ apps: null, words: [] })

    function searchable() {
        if (found.apps !== all) {
            found.apps = all;
            found.words = all.map((e, i) => {
                const name = (e.name || "").toLowerCase();
                return {
                    entry: e, id: e.id, place: i,
                    name: name,
                    nameWords: name.split(/[\s\-_.]+/),
                    generic: (e.genericName || "").toLowerCase(),
                    keys: (e.keywords || []).join(" ").toLowerCase(),
                    comment: (e.comment || "").toLowerCase(),
                    exec: (e.execString || "").toLowerCase().split(" ")[0].split("/").pop()
                };
            });
        }
        return found.words;
    }

    // (what the last scan found, as a checksum)
    property string scanned: ""

    // The scan's lines: a folder of desktop files ("\x1d" and its path),
    // then grep's "path:Key=value" lines for the files in it
    function parseScan(text) {
        const sum = Qt.md5(text);
        if (sum === scanned) return;
        scanned = sum;
        const map = {};
        const more = {};
        const owner = {};
        let dir = "";
        for (const line of text.split("\n")) {
            if (line.startsWith("\x1d")) {
                dir = line.slice(1);
                continue;
            }
            const end = line.indexOf(".desktop:");
            if (end < 0 || !line.startsWith(dir + "/")) continue;
            const file = line.slice(0, end + 8);
            const id = file.slice(dir.length + 1, -8).replace(/\//g, "-");
            // (the first file found for an id is the one in use)
            if (owner[id] === undefined) owner[id] = file;
            else if (owner[id] !== file) continue;
            const kv = line.slice(end + 9);
            const eq = kv.indexOf("=");
            if (eq <= 0) continue;
            const key = kv.slice(0, eq);
            if (key === "Type") continue;
            const value = kv.slice(eq + 1).trim();
            const vals = value.split(";").map(s => s.trim()).filter(s => s !== "");
            if (key === "OnlyShowIn" || key === "NotShowIn") {
                if (!map[id]) map[id] = {};
                if (key === "OnlyShowIn" && !map[id].only) map[id].only = vals;
                if (key === "NotShowIn" && !map[id].not) map[id].not = vals;
                continue;
            }
            if (!more[id]) more[id] = { mimes: [], pref: 0, termArg: null };
            if (key === "MimeType" && more[id].mimes.length === 0) more[id].mimes = vals.map(v => v.toLowerCase());
            else if (key === "InitialPreference") more[id].pref = parseInt(value) || 0;
            else if (key === "X-TerminalArgExec" && more[id].termArg === null) more[id].termArg = value;
        }
        showIn = map;
        info = more;
        files = owner;
        revision++;
    }

    Process {
        id: scan
        command: ["sh", "-c", `
            IFS=:
            for d in "\${XDG_DATA_HOME:-$HOME/.local/share}" \${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do
                a="$d/applications"
                [ -d "$a" ] || continue
                printf '\\035%s\\n' "$a"
                grep -RsE '^(Type|OnlyShowIn|NotShowIn|MimeType|InitialPreference|X-TerminalArgExec)=' --include='*.desktop' "$a"
            done`]
        stdout: StdioCollector {
            onStreamFinished: root.parseScan(text)
        }
    }

    // Look again from the start (Kirkshell Settings, when it shows apps)
    function rescan() {
        scanLater.stop();
        if (!scan.running) scan.running = true;
    }

    // As the shell starts, once Quickshell has found the apps, and again when
    // apps are installed or removed
    Component.onCompleted: if (DesktopEntries.applications.values.length > 0) rescan()
    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            // kirkus: look every app up again right away. One with two desktop
            // files (another in the home folder, to change or hide it) gets a
            // new entry each time Quickshell reads them, and its old one is
            // gone a moment later: with that, the launcher froze as it opened,
            // and the app's button on the panel did nothing
            root.revision++;
            if (root.scanned === "") root.rescan();
            else scanLater.restart();
        }
    }

    Timer {
        id: scanLater
        interval: 2000
        onTriggered: scan.running = true
    }
}
