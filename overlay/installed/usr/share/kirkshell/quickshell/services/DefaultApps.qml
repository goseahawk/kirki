pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Default apps: the app that opens web links, folders and each kind of
// file, and the terminal. Read and saved the way Plasma's System Settings
// does (mimeapps.list, the freedesktop.org standard every desktop reads,
// and kdeglobals for the terminal), so KDE apps, other apps and System
// Settings all agree.
Singleton {
    id: root

    // The kinds of app. Each lists the apps of its category that open one
    // of its main types (`always`); choosing one makes it the default for
    // the types it opens, and for those in `always` whatever it says. The
    // one chosen now is the default for `mime` (for a browser, the one for
    // https links, as KDE apps look for that one first). The types are
    // Plasma's.
    readonly property var kinds: [
        { id: "browser", name: "Web browser", categories: [], mime: "x-scheme-handler/https",
          always: ["x-scheme-handler/http", "x-scheme-handler/https"],
          // (and web pages saved as files, as other desktops do)
          types: ["x-scheme-handler/http", "x-scheme-handler/https", "text/html", "application/xhtml+xml"] },
        { id: "files", name: "File manager", categories: ["FileManager"], mime: "inode/directory",
          always: ["inode/directory"], types: ["inode/directory"] },
        { id: "email", name: "Email", categories: ["Email"], mime: "x-scheme-handler/mailto",
          always: ["x-scheme-handler/mailto"], types: ["x-scheme-handler/mailto"] },
        { id: "terminal", name: "Terminal", categories: ["TerminalEmulator"], mime: "", always: [], types: [] },
        { id: "text", name: "Text editor", categories: ["TextEditor"], mime: "text/plain", always: ["text/plain"],
          types: ["text/plain", "text/x-cmake", "text/markdown", "application/x-docbook+xml", "application/json",
                  "application/x-yaml"] },
        { id: "images", name: "Image viewer", categories: ["Viewer"], mime: "image/png", always: ["image/png"],
          types: ["image/png", "image/jpeg", "image/webp", "image/avif", "image/heif", "image/bmp", "image/x-icns"] },
        { id: "music", name: "Music player", categories: ["Player"], mime: "audio/mpeg", always: ["audio/mpeg"],
          types: ["audio/aac", "audio/mp4", "audio/mpeg", "audio/mpegurl", "audio/ogg", "audio/vnd.rn-realaudio",
                  "audio/vorbis", "audio/x-flac", "audio/x-mp3", "audio/x-mpegurl", "audio/x-ms-wma",
                  "audio/x-musepack", "audio/x-oggflac", "audio/x-pn-realaudio", "audio/x-scpls", "audio/x-speex",
                  "audio/x-vorbis", "audio/x-vorbis+ogg", "audio/x-wav"] },
        // (players such as VLC say only "Player")
        { id: "video", name: "Video player", categories: ["Video", "Player"], mime: "video/mp4", always: ["video/mp4"],
          types: ["video/3gp", "video/3gpp", "video/3gpp2", "video/avi", "video/divx", "video/dv", "video/fli",
                  "video/flv", "video/mp2t", "video/mp4", "video/mp4v-es", "video/mpeg", "video/msvideo", "video/ogg",
                  "video/quicktime", "video/vnd.divx", "video/vnd.mpegurl", "video/vnd.rn-realvideo", "video/webm",
                  "video/x-avi", "video/x-flv", "video/x-m4v", "video/x-matroska", "video/x-mpeg2", "video/x-ms-asf",
                  "video/x-msvideo", "video/x-ms-wmv", "video/x-ms-wmx", "video/x-ogm", "video/x-ogm+ogg",
                  "video/x-theora", "video/x-theora+ogg", "application/x-matroska"] },
        { id: "pdf", name: "PDF viewer", categories: [], mime: "application/pdf", always: ["application/pdf"],
          types: ["application/pdf"] },
        { id: "archives", name: "Archive manager", categories: ["Archiving"], mime: "application/zip",
          always: ["application/zip"],
          types: ["application/x-tar", "application/x-compressed-tar", "application/x-bzip-compressed-tar",
                  "application/x-tarz", "application/x-xz-compressed-tar", "application/x-lzma-compressed-tar",
                  "application/x-lzip-compressed-tar", "application/x-tzo", "application/x-lrzip-compressed-tar",
                  "application/x-lz4-compressed-tar", "application/x-zstd-compressed-tar", "application/x-cd-image",
                  "application/x-bcpio", "application/x-cpio", "application/x-cpio-compressed", "application/x-sv4cpio",
                  "application/x-sv4crc", "application/x-source-rpm", "application/vnd.ms-cab-compressed",
                  "application/x-xar", "application/x-iso9660-appimage", "application/x-archive", "application/vnd.rar",
                  "application/x-rar", "application/x-7z-compressed", "application/zip", "application/x-compress",
                  "application/gzip", "application/x-bzip", "application/x-lzma", "application/x-xz",
                  "application/zstd", "application/x-lha"] }
    ]

    function kindOf(id) {
        for (const k of kinds)
            if (k.id === id) return k;
        return null;
    }

    // What went wrong saving the last choice ("" if nothing)
    property string error: ""

    // Where the lists are ----------------------------------------------------

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || (home + "/.config")
    readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (home + "/.local/share")
    readonly property var configDirs: dirList(Quickshell.env("XDG_CONFIG_DIRS"), "/etc/xdg")
    readonly property var dataDirs: dirList(Quickshell.env("XDG_DATA_DIRS"), "/usr/local/share:/usr/share")
    readonly property var desktops: String(Quickshell.env("XDG_CURRENT_DESKTOP") || "").split(":")
        .map(d => d.trim().toLowerCase()).filter(d => d !== "")

    function dirList(value, fallback) {
        return String(value || fallback).split(":").filter(d => d !== "").map(d => d.replace(/(.)\/+$/, "$1"));
    }

    // The lists of default apps, most important first, in the standard's
    // order: the config folders, then the apps folders; in each, this
    // desktop's own list ("hyprland-mimeapps.list"), then the common one.
    readonly property var listPaths: {
        const names = desktops.map(d => d + "-mimeapps.list").concat(["mimeapps.list"]);
        const dirs = [configHome].concat(configDirs, [dataHome + "/applications"], dataDirs.map(d => d + "/applications"));
        const out = [];
        for (const d of dirs)
            for (const n of names)
                if (out.indexOf(d + "/" + n) < 0) out.push(d + "/" + n);
        return out;
    }

    // A choice is saved where Plasma saves it
    readonly property string userListPath: configHome + "/mimeapps.list"

    // Reading them ------------------------------------------------------------

    // Each list read, most important first: { path, defaults, added,
    // removed }, each a map of MIME type → desktop ids (without ".desktop")
    property var lists: []

    Variants {
        id: listFiles
        model: root.listPaths

        FileView {
            required property var modelData
            property bool ok: false
            path: modelData
            printErrors: false
            // (the system's lists change only with updates)
            watchChanges: String(modelData).startsWith(root.configHome + "/")
            onFileChanged: reload()
            onLoaded: { ok = true; parseLater.restart(); }
            onLoadFailed: { ok = false; parseLater.restart(); }
            onSaveFailed: e => root.error = "The choice could not be saved in " + modelData + ": " + FileViewError.toString(e)
        }
    }

    Timer {
        id: parseLater
        interval: 50
        onTriggered: root.parseLists()
    }

    // (type names are made proper once the MIME database is in)
    Connections {
        target: DesktopFiles
        function onMimeRevisionChanged() {
            parseLater.restart();
        }
    }

    function bare(id) {
        return String(id || "").trim().replace(/\.desktop$/, "");
    }

    function parseLists() {
        const groups = { "Default Applications": "defaults", "Added Associations": "added", "Removed Associations": "removed" };
        const out = [];
        for (const f of listFiles.instances) {
            if (!f.ok) continue;
            // Each group's lines. A type written twice (or a group that is
            // in the file twice) counts as KDE and GTK read it: the last one.
            const raw = { defaults: {}, added: {}, removed: {} };
            let into = null;
            for (const text of f.text().split("\n")) {
                const line = text.trim();
                if (line === "" || line[0] === "#") continue;
                const g = line.match(/^\[(.*)\]$/);
                if (g) {
                    into = groups[g[1]] ? raw[groups[g[1]]] : null;
                    continue;
                }
                const eq = line.indexOf("=");
                if (!into || eq <= 0) continue;
                into[line.slice(0, eq).trim()] = line.slice(eq + 1).split(";").map(s => bare(s)).filter(s => s !== "");
            }
            // (and a type written under two of its names counts under both)
            const l = { path: String(f.modelData), defaults: {}, added: {}, removed: {} };
            for (const group in raw) {
                for (const key in raw[group]) {
                    const mime = DesktopFiles.canonical(key);
                    l[group][mime] = (l[group][mime] || []).concat(raw[group][key]);
                }
            }
            out.push(l);
        }
        out.sort((a, b) => listPaths.indexOf(a.path) - listPaths.indexOf(b.path));
        lists = out;
    }

    // MIME type → the apps whose desktop files say they open it
    readonly property var declared: {
        const out = {};
        const info = Apps.info;
        for (const id in info) {
            for (const m of info[id].mimes) {
                const c = DesktopFiles.canonical(m);
                if (!out[c]) out[c] = [];
                if (out[c].indexOf(id) < 0) out[c].push(id);
            }
        }
        return out;
    }

    function entryOf(id) {
        const b = bare(id);
        return b !== "" ? (DesktopEntries.byId(b) || null) : null;
    }

    function nameOf(id) {
        const e = entryOf(id);
        return e ? e.name : bare(id);
    }

    // Does the app open this type, or a kind of it? (As Plasma checks)
    function opens(id, mime) {
        const i = Apps.info[bare(id)];
        if (!i || i.mimes.length === 0) return false;
        const want = [DesktopFiles.canonical(mime)].concat(DesktopFiles.ancestorsOf(mime));
        return i.mimes.some(m => want.indexOf(DesktopFiles.canonical(m)) >= 0);
    }

    // The apps for one type, best first, as the standard has it: the first
    // installed default of the most important list, then the apps added in
    // the lists (less those a more important list removed), then those that
    // say they open it, by their own preference.
    function rankedIds(mime) {
        const out = [];
        const seen = {};
        const removed = {};
        let found = false;
        for (const l of lists) {
            for (const id of (l.defaults[mime] || [])) {
                if (entryOf(id)) {
                    out.push(id);
                    seen[id] = true;
                    found = true;
                    break;
                }
            }
            if (found) break;
        }
        const add = id => {
            if (seen[id] || removed[id] || !entryOf(id)) return;
            seen[id] = true;
            out.push(id);
        };
        for (const l of lists) {
            for (const id of (l.added[mime] || [])) add(id);
            for (const id of (l.removed[mime] || [])) removed[id] = true;
        }
        const pref = id => (Apps.info[id] || {}).pref || 0;
        const others = (declared[mime] || []).slice().sort((a, b) => pref(b) - pref(a) || nameOf(a).localeCompare(nameOf(b)));
        for (const id of others) add(id);
        return out;
    }

    // The app that opens a type now (its id, or "" if none does): the one
    // for the type itself, else for what it is a kind of
    function defaultFor(mime) {
        const m = DesktopFiles.canonical(mime);
        for (const t of [m].concat(DesktopFiles.ancestorsOf(m))) {
            const ids = rankedIds(t);
            if (ids.length > 0) return ids[0];
        }
        return "";
    }

    // The apps that open a type, the default first (for "Open With")
    function appsFor(mime) {
        const m = DesktopFiles.canonical(mime);
        const out = [];
        for (const t of [m].concat(DesktopFiles.ancestorsOf(m))) {
            for (const id of rankedIds(t)) {
                const e = entryOf(id);
                if (e && !e.noDisplay && Apps.visible(e) && out.indexOf(e) < 0) out.push(e);
            }
        }
        return out;
    }

    // The default app of a kind (its id, or "" if there is none)
    function currentId(kindId) {
        const kind = kindOf(kindId);
        if (!kind) return "";
        if (kind.id === "terminal") return currentTerminal();
        return defaultFor(kind.mime);
    }

    // The apps to choose from for a kind (every app, if `everything`), by
    // name, with the one chosen now
    function choices(kindId, everything) {
        const kind = kindOf(kindId);
        if (!kind) return [];
        const current = entryOf(currentId(kindId));
        const list = [];
        for (const e of DesktopEntries.applications.values) {
            if (e.noDisplay || !Apps.visible(e) || e === current) continue;
            if (!everything) {
                const cats = e.categories || [];
                if (kind.categories.length > 0 && !kind.categories.some(c => cats.indexOf(c) >= 0)) continue;
                if (kind.always.length > 0 && !kind.always.some(t => opens(e.id, t))) continue;
            }
            // (one app under two names, such as Okular for PDFs)
            if (current && e.name === current.name) continue;
            list.push(e);
        }
        if (current) list.push(current);
        list.sort((a, b) => a.name.localeCompare(b.name));
        return list;
    }

    // Choosing --------------------------------------------------------------

    function choose(kindId, id) {
        const kind = kindOf(kindId);
        const e = entryOf(id);
        if (!kind || !e) return;
        error = "";
        if (kind.id === "terminal") {
            saveTerminal(e);
            return;
        }
        // the types the app opens (as Plasma), and the main ones anyway
        const types = kind.types.filter(t => kind.always.indexOf(t) >= 0 || opens(id, t));
        saveDefaults(types, bare(id) + ".desktop");
    }

    FileView {
        id: userList
        // FileViewError of the last read (0: none)
        property int problem: 0
        path: root.userListPath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: problem = 0
        onLoadFailed: e => problem = e
        onSaved: {
            // KDE apps look up the defaults in a cache: bring it up to date
            Quickshell.execDetached(["kbuildsycoca6"]);
            root.refresh();
        }
        onSaveFailed: e => root.error = "The choice could not be saved in " + root.userListPath + ": " + FileViewError.toString(e)
    }

    // Saves `app` as the default for `types`, as Plasma does: first in the
    // standard's "Default Applications", and first of the apps "added" for
    // each type. Leaves everything else in the file as it is.
    function saveDefaults(types, app) {
        userList.waitForJob();
        if (userList.problem !== 0 && userList.problem !== FileViewError.FileNotFound) {
            error = "Nothing was changed: " + userListPath + " could not be read (" + FileViewError.toString(userList.problem) + ").";
            return;
        }
        const text = userList.problem === FileViewError.FileNotFound ? "" : userList.text();
        userList.setText(editList(text, types, app, true));
        // A list for this desktop alone ("hyprland-mimeapps.list") counts for
        // more than that one: where it names apps for these types, it names
        // this one now, or the old choice would still win.
        for (const f of listFiles.instances) {
            const path = String(f.modelData);
            if (!f.ok || path === userListPath || !path.startsWith(configHome + "/")) continue;
            const old = f.text();
            const edited = editList(old, types, app, false);
            if (edited !== old) f.setText(edited);
        }
        if (types.indexOf("x-scheme-handler/http") >= 0) saveBrowserApplication(app);
    }

    // The text of a list with `app` first for `types`: their default (in
    // "Default Applications") and the first of the apps "added" for them.
    // A type that is there more than once (or in a group that is) is
    // changed everywhere. With `add` false, only types already there are
    // changed. Everything else stays as it is; the text is the same if
    // nothing changed.
    function editList(text, types, app, add) {
        const lines = text === "" ? [] : text.split("\n");
        if (lines.length > 0 && lines[lines.length - 1] === "") lines.pop();
        let changed = false;
        // the groups with this name: each one's header line, and the line
        // after its last one
        const groupsNamed = name => {
            const out = [];
            let open = null;
            for (let i = 0; i < lines.length; i++) {
                const h = lines[i].trim().match(/^\[(.*)\]$/);
                if (!h) continue;
                if (open) {
                    open.end = i;
                    out.push(open);
                    open = null;
                }
                if (h[1] === name) open = { start: i, end: lines.length };
            }
            if (open) out.push(open);
            return out;
        };
        const keyOf = line => {
            const eq = line.indexOf("=");
            return eq > 0 ? line.slice(0, eq).trim() : "";
        };
        const setAll = (group, valueFor) => {
            for (const mime of types) {
                const at = [];
                for (const g of groupsNamed(group)) {
                    for (let i = g.start + 1; i < g.end; i++)
                        if (keyOf(lines[i]) === mime) at.push(i);
                }
                if (at.length > 0) {
                    // (from the last one, the one that counts)
                    const last = lines[at[at.length - 1]];
                    const line = mime + "=" + valueFor(last.slice(last.indexOf("=") + 1));
                    for (const i of at) {
                        if (lines[i] !== line) changed = true;
                        lines[i] = line;
                    }
                    continue;
                }
                if (!add) continue;
                let g = groupsNamed(group)[0];
                if (!g) {
                    if (lines.length > 0 && lines[lines.length - 1].trim() !== "") lines.push("");
                    lines.push("[" + group + "]");
                    g = { start: lines.length - 1, end: lines.length };
                }
                // after the group's last line that isn't empty
                let pos = g.end;
                while (pos > g.start + 1 && lines[pos - 1].trim() === "") pos--;
                lines.splice(pos, 0, mime + "=" + valueFor(""));
                changed = true;
            }
        };
        setAll("Default Applications", () => app + ";");
        setAll("Added Associations", old => {
            const ids = old.split(";").map(s => s.trim()).filter(s => s !== "" && s !== app);
            return [app].concat(ids).join(";") + ";";
        });
        return changed ? lines.join("\n") + "\n" : text;
    }

    // KDE's old place for the browser (BrowserApplication in kdeglobals).
    // Plasma no longer uses it, but where it is still there, tools such as
    // xdg-settings may read it: it names the new browser too.
    Process {
        id: browserAppWriter
        stderr: StdioCollector { id: browserAppWriterErr }
        onExited: code => {
            if (code !== 0) root.error = "The browser could not be saved in kdeglobals: " + browserAppWriterErr.text.trim();
        }
    }

    function saveBrowserApplication(app) {
        browserAppWriter.running = false;
        browserAppWriter.command = ["sh", "-c",
            '[ -z "$(kreadconfig6 --file kdeglobals --group General --key BrowserApplication)" ] || ' +
            'kwriteconfig6 --file kdeglobals --group General --key BrowserApplication --notify "$1"',
            "sh", app];
        browserAppWriter.running = true;
    }

    // The terminal -------------------------------------------------------------
    // Plasma keeps it in kdeglobals: TerminalService (its desktop file) and
    // TerminalApplication (the command). Konsole if neither is set.

    property string terminalService: ""
    property string terminalApplication: ""

    function terminals() {
        return DesktopEntries.applications.values.filter(e => !e.noDisplay && Apps.visible(e)
                                                         && (e.categories || []).indexOf("TerminalEmulator") >= 0);
    }

    function currentTerminal() {
        const service = bare(terminalService);
        if (service !== "" && entryOf(service)) return service;
        const word = terminalApplication.split(/\s+/)[0].split("/").pop();
        if (word !== "") {
            for (const e of terminals())
                if (String(e.command[0] || "").split("/").pop() === word) return bare(e.id);
        }
        if (entryOf("org.kde.konsole")) return "org.kde.konsole";
        const list = terminals();
        return list.length > 0 ? bare(list[0].id) : "";
    }

    function readTerminal() {
        terminalService = Theme.value("General", "TerminalService", "");
        terminalApplication = Theme.value("General", "TerminalApplication", "");
    }

    Component.onCompleted: readTerminal()

    // (System Settings may change it too. While it is being saved here, the
    // new one is shown already.)
    Connections {
        target: Theme
        function onSchemeChanged() { if (!terminalWriter.running) root.readTerminal(); }
    }

    Process {
        id: terminalWriter
        stderr: StdioCollector { id: terminalWriterErr }
        onExited: code => {
            if (code === 0) return;
            root.error = "The terminal could not be saved: " + terminalWriterErr.text.trim();
            root.readTerminal();
        }
    }

    function saveTerminal(e) {
        // the command without the desktop file's %u and the like
        const exec = String(e.execString || "").replace(/\s+%[a-zA-Z]/g, "").replace(/%%/g, "%").trim()
                     || (e.command || []).join(" ");
        const service = bare(e.id) + ".desktop";
        terminalWriter.command = ["sh", "-c",
            'kwriteconfig6 --file kdeglobals --group General --key TerminalApplication --notify "$1" && ' +
            'kwriteconfig6 --file kdeglobals --group General --key TerminalService --notify "$2"',
            "sh", exec, service];
        terminalWriter.running = true;
        // (shown straight away)
        terminalService = service;
        terminalApplication = exec;
    }

    // Read everything again (Kirkshell Settings does, when it shows them)
    function refresh() {
        for (const f of listFiles.instances) f.reload();
        Apps.rescan();
    }
}
