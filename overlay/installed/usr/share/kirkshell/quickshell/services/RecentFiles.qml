pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Files you opened lately, newest first, from the list apps keep of them
// (~/.local/share/recently-used.xbel: KDE and GTK apps write it). Files
// that are gone are left out.
Singleton {
    id: root

    readonly property string file: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/recently-used.xbel"
    // [{ path, name, folder, icon, time }]
    property var files: []
    // Read from the list, before checking which files are still there
    property var candidates: []

    function open(path) {
        Quickshell.execDetached(["xdg-open", path]);
    }

    // An icon for a file: by its type, or else by its name
    function iconFor(path, mime) {
        if (mime === "inode/directory") return "folder";
        const ext = (path.split(".").pop() || "").toLowerCase();
        const map = {
            pdf: "application-pdf", png: "image-x-generic", jpg: "image-x-generic", jpeg: "image-x-generic",
            gif: "image-x-generic", webp: "image-x-generic", svg: "image-svg+xml", mp3: "audio-x-generic",
            flac: "audio-x-generic", ogg: "audio-x-generic", wav: "audio-x-generic", mp4: "video-x-generic",
            mkv: "video-x-generic", webm: "video-x-generic", odt: "x-office-document", doc: "x-office-document",
            docx: "x-office-document", ods: "x-office-spreadsheet", xlsx: "x-office-spreadsheet", csv: "text-csv",
            odp: "x-office-presentation", pptx: "x-office-presentation", zip: "application-zip",
            tar: "application-x-tar", gz: "application-x-compressed-tar", txt: "text-plain", md: "text-markdown"
        };
        return map[ext] || "text-x-generic";
    }

    // When a file was last opened, in a few words
    function when(d) {
        const now = new Date();
        const secs = (now.getTime() - d.getTime()) / 1000;
        if (isNaN(secs)) return "";
        if (secs < 60) return "Just now";
        if (secs < 3600) return Math.floor(secs / 60) + " min ago";
        if (d.toDateString() === now.toDateString()) return Qt.formatTime(d, Settings.timeFormat(false));
        const yesterday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);
        if (d.toDateString() === yesterday.toDateString()) return "Yesterday";
        return Settings.dateText(d, now.getFullYear() === d.getFullYear() ? "MMM d" : "MMM d, yyyy");
    }

    function xmlText(s) {
        return s.replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&amp;/g, "&");
    }

    function parse(text) {
        const list = [];
        const re = /<bookmark\b([^>]*)>([\s\S]*?)<\/bookmark>/g;
        let m;
        while ((m = re.exec(text)) !== null) {
            const attr = name => {
                const a = m[1].match(new RegExp("\\b" + name + "=\"([^\"]*)\""));
                return a ? a[1] : "";
            };
            const href = xmlText(attr("href"));
            if (!href.startsWith("file://")) continue;
            let path;
            try {
                path = decodeURIComponent(href.slice(7));
            } catch (e) {
                continue;
            }
            if (!path.startsWith("/")) continue;
            const time = new Date(attr("visited") || attr("modified") || attr("added"));
            const mime = (m[2].match(/mime-type\s+type="([^"]*)"/) || [])[1] || "";
            list.push({ path: path, mime: mime, time: time });
        }
        list.sort((a, b) => (b.time.getTime() || 0) - (a.time.getTime() || 0));
        const seen = {};
        return list.filter(f => {
            if (seen[f.path]) return false;
            seen[f.path] = true;
            return true;
        }).slice(0, 30);
    }

    function update(text) {
        candidates = parse(text);
        checker.running = false;
        if (candidates.length === 0) {
            files = [];
            return;
        }
        checker.command = ["sh", "-c", 'for f; do [ -e "$f" ] && printf "%s\\n" "$f"; done', "sh"].concat(candidates.map(f => f.path));
        checker.running = true;
    }

    Process {
        id: checker
        stdout: StdioCollector {
            onStreamFinished: {
                const there = {};
                for (const p of text.split("\n")) if (p !== "") there[p] = true;
                const home = Quickshell.env("HOME") || "";
                root.files = root.candidates.filter(f => there[f.path]).map(f => {
                    const slash = f.path.lastIndexOf("/");
                    const dir = f.path.slice(0, slash) || "/";
                    return {
                        path: f.path,
                        name: f.path.slice(slash + 1),
                        folder: home !== "" && (dir === home || dir.startsWith(home + "/")) ? "~" + dir.slice(home.length) : dir,
                        icon: f.mime !== "" && f.mime !== "inode/directory" ? f.mime.replace("/", "-") : root.iconFor(f.path, f.mime),
                        fallbackIcon: root.iconFor(f.path, f.mime),
                        time: f.time
                    };
                });
            }
        }
    }

    FileView {
        path: root.file
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.update(text())
        onLoadFailed: root.update("")
    }
}
