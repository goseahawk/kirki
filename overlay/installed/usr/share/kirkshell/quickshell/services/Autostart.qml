pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Apps that start when you log in: the desktop files in
// ~/.config/autostart and /etc/xdg/autostart (XDG autostart, which systemd
// starts with the session: xdg-desktop-autostart.target). Yours take the
// place of the system's of the same name, so a system one is turned off by
// a copy of it in ~/.config/autostart with Hidden=true, as other desktops
// do. Only the ones that would start in Kirkshell are listed: not those
// for other desktops (OnlyShowIn, NotShowIn) or whose program is missing.
Singleton {
    id: root

    // [{ id, file, system (from /etc/xdg), own (only in yours), name,
    //    comment, icon, on }], by name
    property var entries: []
    property bool loaded: false
    property bool busy: false
    property string error: ""

    readonly property string folder: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/autostart"
    readonly property var desktops: (Quickshell.env("XDG_CURRENT_DESKTOP") || "Hyprland").split(":")

    function load() {
        if (!reader.running) reader.running = true;
    }

    // ---- changes, one at a time; systemd then reads them again
    property var queue: []
    function run(command) {
        error = "";
        queue = queue.concat([command]);
        next();
    }
    function next() {
        if (changer.running || queue.length === 0) return;
        changer.command = queue[0];
        queue = queue.slice(1);
        busy = true;
        changer.running = true;
    }

    // (each runs: sh -c SCRIPT sh FOLDER ARGS...)
    function script(text, args) {
        return ["sh", "-c", 'set -e; dir=$1; shift; mkdir -p "$dir"; ' + text + '; systemctl --user daemon-reload 2>/dev/null || true',
                "sh", folder].concat(args);
    }

    function setOn(entry, on) {
        run(script(
            'f="$dir/$1"; [ -f "$f" ] || cp -- "$2" "$f"; ' +
            'kwriteconfig6 --file "$f" --group "Desktop Entry" --key Hidden "$3"; ' +
            'if [ "$3" = false ] && grep -q "^X-GNOME-Autostart-enabled=false" "$f"; then ' +
            'kwriteconfig6 --file "$f" --group "Desktop Entry" --key X-GNOME-Autostart-enabled true; fi',
            [entry.id, entry.file, on ? "false" : "true"]));
    }

    // an app from the launcher's list (its desktop file)
    function add(file) {
        const id = file.split("/").pop();
        run(script(
            'f="$dir/$1"; if [ -f "$f" ]; then kwriteconfig6 --file "$f" --group "Desktop Entry" --key Hidden false; ' +
            'else cp -- "$2" "$f"; fi',
            [id, file]));
    }

    // only one of yours with no system one of the same name (into the trash)
    function remove(entry) {
        if (!entry.own) return;
        run(script(
            'f="$dir/$1"; gio trash -- "$f" 2>/dev/null || kioclient move "$f" trash:/ 2>/dev/null || mv -f -- "$f" "$f.removed"',
            [entry.id]));
    }

    Process {
        id: reader
        command: ["sh", "-c", `
            entry() {
                awk -v where="$1" -v file="$2" '
                    /^\\[/ { inside = ($0 == "[Desktop Entry]") }
                    inside && /^[A-Za-z0-9-]+=/ {
                        i = index($0, "="); k = substr($0, 1, i - 1)
                        if (!(k in v)) v[k] = substr($0, i + 1)
                    }
                    END {
                        printf "entry\\t%s\\t%s", where, file
                        n = split("Name Comment Icon Exec Hidden OnlyShowIn NotShowIn X-GNOME-Autostart-enabled TryExec X-GNOME-Autostart-Phase X-systemd-skip X-GNOME-HiddenUnderSystemd Type", keys, " ")
                        for (j = 1; j <= n; j++) { s = v[keys[j]]; gsub(/\\t/, " ", s); printf "\\t%s", s }
                        printf "\\n"
                    }' "$2"
            }
            # (and whether its program is missing: TryExec, or Exec's first word)
            emit() {
                line=$(entry "$1" "$2")
                try=$(printf '%s\\n' "$line" | cut -f12)
                prog=$(printf '%s\\n' "$line" | cut -f7 | awk '{ p = $1; gsub(/"/, "", p); print p }')
                missing=0
                if [ -n "$try" ] && ! command -v "$try" >/dev/null 2>&1; then missing=1; fi
                if [ -n "$prog" ] && ! command -v "$prog" >/dev/null 2>&1; then missing=1; fi
                printf '%s\\t%s\\n' "$line" "$missing"
            }
            for f in "$1"/*.desktop; do [ -f "$f" ] && emit user "$f"; done
            printf '%s\\n' "\${XDG_CONFIG_DIRS:-/etc/xdg}" | tr ':' '\\n' | while read -r d; do
                for f in "$d"/autostart/*.desktop; do [ -f "$f" ] && emit system "$f"; done
            done
        `, "sh", root.folder]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").map(l => l.split("\t"));
                const byId = {};
                const order = [];
                for (const f of lines) {
                    if (f[0] !== "entry" || !f[2]) continue;
                    const id = f[2].split("/").pop();
                    const e = {
                        where: f[1], file: f[2], name: f[3] || "", comment: f[4] || "", icon: f[5] || "",
                        exec: f[6] || "", hidden: f[7] === "true", only: f[8] || "", not: f[9] || "",
                        disabled: f[10] === "false",
                        skip: (f[12] || "") !== "" || f[13] === "true" || f[14] === "true" || (f[15] || "Application") !== "Application",
                        missing: f[16] === "1"
                    };
                    if (!byId[id]) {
                        byId[id] = { id: id, user: null, system: null };
                        order.push(id);
                    }
                    if (e.where === "user") byId[id].user = byId[id].user || e;
                    else byId[id].system = byId[id].system || e;
                }
                const list = [];
                for (const id of order) {
                    const both = byId[id];
                    const e = both.user || both.system;
                    // what systemd's xdg-autostart-generator leaves out (but
                    // yours with a missing app are listed, to be removed)
                    if (e.skip || e.exec === "") continue;
                    if (e.missing && both.system) continue;
                    const only = e.only.split(";").filter(d => d !== "");
                    const not = e.not.split(";").filter(d => d !== "");
                    if (only.length > 0 && !only.some(d => root.desktops.includes(d))) continue;
                    if (not.some(d => root.desktops.includes(d))) continue;
                    // (a system one turned off with a copy: still listed)
                    list.push({
                        id: id,
                        file: e.file,
                        systemFile: both.system ? both.system.file : "",
                        system: both.system !== null,
                        own: both.system === null,
                        name: e.name !== "" ? e.name : id.replace(/\.desktop$/, ""),
                        comment: e.comment,
                        icon: e.icon,
                        missing: e.missing,
                        on: !e.hidden && !e.disabled && !e.missing
                    });
                }
                list.sort((a, b) => a.name.localeCompare(b.name));
                root.entries = list;
                root.loaded = true;
            }
        }
    }

    Process {
        id: changer
        stderr: StdioCollector { id: changerErr }
        onExited: code => {
            root.busy = false;
            if (code !== 0) root.error = changerErr.text.trim().split("\n").pop() || "That didn't work.";
            root.load();
            root.next();
        }
    }
}
