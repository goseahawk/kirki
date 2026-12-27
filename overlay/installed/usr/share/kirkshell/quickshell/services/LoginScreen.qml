pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.common
import "../common/signin.js" as Look

// The login screen (SDDM's, with Kirkshell's theme for it in share/sddm):
// whether it is used, and giving it your wallpaper, colors and clock, so that
// it looks like the lock screen. SDDM can't see your home folder, so they are
// handed over whenever they change (share/kirkshell-admin, "look").
Singleton {
    id: root

    // SDDM shows the login screen; Kirkshell's is there, and is the one used
    property bool sddm: false
    property bool installed: false
    property string theme: ""
    readonly property bool used: sddm && installed && theme === "kirkshell"
    // (switching it on or off)
    property bool busy: false
    property string error: ""

    readonly property string helper: "/usr/local/lib/kirkshell/kirkshell-admin"
    readonly property string themeDir: "/usr/share/sddm/themes/kirkshell"
    readonly property string cache: (Quickshell.env("XDG_CACHE_HOME") || User.home + "/.cache") + "/kirkshell"

    // Called once the shell has started
    function start() {
        load();
        // (the colors, screens and wallpaper are read as the shell starts)
        handOver.interval = 8000;
        handOver.restart();
    }

    function load() {
        reader.running = true;
    }

    function set(on) {
        if (busy) return;
        busy = true;
        error = "";
        switcher.command = ["pkexec", helper, "loginscreen", on ? "on" : "off"];
        switcher.running = true;
    }

    // A look at it, over everything, until Esc is pressed
    function preview() {
        Quickshell.execDetached(["sddm-greeter-qt6", "--test-mode", "--theme", themeDir]);
    }

    Process {
        id: reader
        // (SDDM reads its files in this order; the last Current= wins)
        command: ["sh", "-c", `
            case $(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null) in
                */sddm.service) echo sddm ;;
            esac
            [ ! -r "$1/Main.qml" ] || echo installed
            for f in /usr/lib/sddm/sddm.conf.d/* /etc/sddm.conf.d/* /etc/sddm.conf; do
                [ -f "$f" ] && [ -r "$f" ] || continue
                awk '{ sub(/#.*/, "") }
                     /^[ \\t]*\\[/ { inside = ($0 ~ /^[ \\t]*\\[Theme\\]/) }
                     inside && /^[ \\t]*Current[ \\t]*=/ { sub(/^[^=]*=[ \\t]*/, ""); sub(/[ \\t]*$/, ""); print "theme " $0 }' "$f"
            done`, "sh", root.themeDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                root.sddm = lines.includes("sddm");
                root.installed = lines.includes("installed");
                root.theme = (lines.filter(l => l.startsWith("theme ")).pop() || "").slice(6);
            }
        }
    }

    Process {
        id: switcher
        environment: ({ LC_ALL: "C" })
        stderr: StdioCollector { id: switcherErr }
        onExited: code => {
            root.busy = false;
            const text = switcherErr.text.trim();
            if (/No authentication agent/.test(text))
                root.error = "Kirkshell's password prompt isn't running. Log out and back in, then try again.";
            else if (code === 127 && /No such file/.test(text))
                root.error = "Kirkshell's helper is missing. Run kirkshell update in Konsole, then try again.";
            // (126 and 127: no password given)
            else if (code !== 0 && code !== 126 && code !== 127)
                root.error = text.split("\n").pop() || "That didn't work.";
            root.load();
        }
    }

    // ---- your look, handed over

    // The biggest screen: its wallpaper is the one shown on all of them
    readonly property var screen: Quickshell.screens.reduce((a, b) => !a || b.width * b.height > a.width * a.height ? b : a, null)
    // (with Reduce transparency, the lock screen is plain too)
    readonly property string wallpaper: Theme.glass && screen ? Overview.darkWallpapers[screen.name] || "" : ""
    // Your picture, if it isn't where SDDM finds it itself
    readonly property string picture: User.avatar.startsWith("/var/lib/AccountsService/") ? "" : User.avatar

    readonly property var settings: {
        const l = Qt.locale();
        return {
            accent: plain(Theme.accent),
            accentText: plain(Theme.accentText),
            time: Settings.timeFormat(false),
            date: Look.dateFormat("dddd, MMMM d", l.dateFormat(Locale.ShortFormat)),
            locale: l.name,
            font: Theme.fontFamily
        };
    }
    // How large things are on each monitor: { HDMI1: 1.5 } (HDMI-A-1 here is
    // HDMI-1 or HDMI1 on the login screen)
    readonly property var scales: {
        const all = {};
        for (const m of Hyprland.monitors.values)
            if (m.scale > 0) all[m.name.replace("HDMI-A-", "HDMI").replace(/[^A-Za-z0-9]/g, "")] = Math.round(m.scale * 100) / 100;
        return all;
    }

    // Any of it changed
    readonly property string all: JSON.stringify([used, wallpaper, picture, User.avatarVersion, settings, scales])
    onAllChanged: if (!handOver.running) {
        handOver.interval = 4000;
        handOver.restart();
    }

    // #rrggbb
    function plain(c) {
        return String(Qt.rgba(c.r, c.g, c.b, 1));
    }

    Timer {
        id: handOver
        onTriggered: {
            if (!root.used) return;
            if (checker.running || giver.running || root.drawing !== "") restart();
            else checker.running = true;
        }
    }

    // What is still to be handed over: "wallpaper", "picture", "settings"
    property var steps: []
    property var next: ({})
    // The picture being drawn (quickshell/wallpaper/LoginPicture.qml)
    property string drawing: ""

    // What the login screen has now, and when the pictures were changed
    Process {
        id: checker
        command: ["sh", "-c", `
            mkdir -p "$3"
            for f in "$1" "$2"; do stat -Lc 'file %Y %s' -- "$f" 2>/dev/null || echo file; done
            cat "/var/lib/kirkshell/login/$USER/look.conf" 2>/dev/null`,
            "sh", root.wallpaper, root.picture, root.cache]
        stdout: StdioCollector {
            onStreamFinished: root.compare(text.split("\n"))
        }
    }

    function compare(lines) {
        const has = {};
        for (const line of lines.slice(2)) {
            const m = line.match(/^(\w+)="(.*)"$/);
            if (m) has[m[1]] = m[2];
        }
        const want = Object.assign({}, settings);
        // (the ones of monitors that aren't connected now stay)
        const known = {};
        for (const s of (has.scales || "").split(" ")) {
            const [name, scale] = s.split("=");
            if (name && scale) known[name] = scale;
        }
        Object.assign(known, scales);
        want.scales = Object.keys(known).slice(-16).map(name => name + "=" + known[name]).join(" ");
        // (each picture by its file, and when that was changed)
        const mark = (file, line) => /\d/.test(line) ? String(Qt.md5([1, file, line].join("\n"))) : "";
        want.wallpaper = mark(wallpaper, lines[0]);
        want.picture = mark(picture, lines[1]);

        steps = ["wallpaper", "picture"].filter(k => want[k] !== (has[k] || ""));
        if (Object.keys(want).some(k => want[k] !== has[k])) steps.push("settings");
        next = want;
        step();
    }

    function step() {
        if (steps.length === 0) return;
        const what = steps[0];
        if (what !== "settings" && next[what] !== "") {
            drawing = what;
            tooLong.restart();
        } else {
            give(what, "/dev/null");
        }
    }

    // A picture was drawn, into this file ("" if it couldn't be)
    function drawn(file) {
        if (drawing === "") return;
        const what = drawing;
        drawing = "";
        tooLong.stop();
        if (file !== "") {
            give(what, file);
            return;
        }
        // (not again until something changes)
        next[what] = "";
        steps = steps.slice(1);
        step();
    }

    // (the screens may be off)
    Timer {
        id: tooLong
        interval: 20000
        onTriggered: {
            root.drawing = "";
            root.steps = [];
            handOver.interval = 300000;
            handOver.restart();
        }
    }

    function give(what, file) {
        giver.environment = { LC_ALL: "C", KS_LOOK: Object.keys(next).map(k => k + "=" + next[k]).join("\n") };
        giver.command = ["sh", "-c", 'if [ "$2" = settings ]; then printf "%s\\n" "$KS_LOOK"; else cat "$3"; fi | pkexec "$1" look "$2"',
                         "sh", helper, what, file];
        giver.running = true;
    }

    Process {
        id: giver
        stderr: StdioCollector { id: giverErr }
        onExited: code => {
            if (code !== 0) {
                console.warn("Could not give the login screen your look:", giverErr.text.trim());
                root.steps = [];
                return;
            }
            root.steps = root.steps.slice(1);
            root.step();
        }
    }
}
