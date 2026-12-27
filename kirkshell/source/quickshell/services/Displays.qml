pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.common

// Screens, for the Displays page of Kirkshell Settings: what Hyprland
// reports, the settings saved in ~/.config/kirkshell/displays.json and the
// laptop lid. Kirkshell's Hyprland config applies the saved settings
// (hypr/kirkshell/displays.lua); the helpers here work out screen names and
// layouts the same way it does.
Singleton {
    id: root

    // Connected screens, as `hyprctl monitors all` lists them
    property var monitors: []
    // Saved settings: { outputs: { <screen>: {...} }, layouts: { <screens>: {...} } }
    property var saved: ({ outputs: {}, layouts: {} })
    // Laptop lid: "open", "closed", or "" when there is none
    property string lid: ""
    // The screen list has been read at least once
    property bool ready: false

    readonly property string file: Settings.dir + "/displays.json"

    // New settings were saved and handed to Hyprland
    signal applied
    signal failed(string message)

    function refresh() {
        refreshTimer.restart();
    }

    function isInternal(name) {
        return /^(eDP|LVDS|DSI)/.test(name || "");
    }

    // The names screens are saved under: make, model and serial number
    // (Hyprland's description), with the port added when two connected
    // screens share one.
    function screenKeys(mons) {
        const count = {};
        const keys = {};
        for (const m of mons) {
            const d = m.description !== "" ? m.description : m.name;
            count[d] = (count[d] || 0) + 1;
        }
        for (const m of mons) {
            const d = m.description !== "" ? m.description : m.name;
            keys[m.name] = count[d] > 1 ? `${d} (${m.name})` : d;
        }
        return keys;
    }

    // Sorted by character codes, as displays.lua sorts them byte by byte
    function codeOrder(a, b) {
        const x = Array.from(a), y = Array.from(b);
        for (let i = 0; i < Math.min(x.length, y.length); i++) {
            const d = x[i].codePointAt(0) - y[i].codePointAt(0);
            if (d !== 0) return d;
        }
        return x.length - y.length;
    }

    // Layouts are saved for each set of screens that are on together
    function layoutKey(keys) {
        return keys.slice().sort(codeOrder).join("|");
    }

    // "1920x1080@60.00Hz" -> { w, h, r }
    function parseMode(text) {
        const m = String(text || "").match(/^(\d+)x(\d+)(?:@([\d.]+))?/);
        if (!m) return null;
        return { w: Number(m[1]), h: Number(m[2]), r: m[3] ? Math.round(Number(m[3]) * 100) / 100 : 0 };
    }

    // Hyprland takes a scale as it is when the screen's size divides by it
    // evenly; otherwise it picks one nearby and warns. These find the one it
    // would pick, so the choice shown is the one you get.
    function scaleFits(w, h, k) {
        const s = k / 120;
        return Number.isInteger(w / s) && Number.isInteger(h / s);
    }

    function fitScale(w, h, scale) {
        const k = Math.round(scale * 120);
        if (scaleFits(w, h, k)) return k / 120;
        for (let i = 1; i < 90; i++) {
            if (scaleFits(w, h, k + i)) return (k + i) / 120;
            if (k - i > 0 && scaleFits(w, h, k - i)) return (k - i) / 120;
        }
        return null;
    }

    // Save new settings and have Hyprland apply them
    function save(data) {
        pending = JSON.stringify(data, null, 2) + "\n";
        retried = false;
        store.setText(pending);
    }

    property string pending: ""
    property bool retried: false

    FileView {
        id: store

        path: root.file
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let data = null;
            try {
                data = JSON.parse(text());
            } catch (e) {
                data = null;
            }
            if (!data || typeof data !== "object" || Array.isArray(data)) data = {};
            if (!data.outputs || typeof data.outputs !== "object") data.outputs = {};
            if (!data.layouts || typeof data.layouts !== "object") data.layouts = {};
            root.saved = data;
        }
        onLoadFailed: root.saved = { outputs: {}, layouts: {} }
        onSaved: {
            root.pending = "";
            Hyprland.dispatch("kirkshell.apply_displays()");
            root.applied();
            // Hyprland changes the screens when it draws the next frame
            afterApply.round = 0;
            afterApply.restart();
        }
        onSaveFailed: error => {
            if (!root.retried) {
                // the settings folder may not be there yet
                root.retried = true;
                mkdir.running = true;
            } else {
                root.failed("Could not save " + root.file);
            }
        }
    }

    Process {
        id: mkdir
        command: ["mkdir", "-p", Settings.dir]
        onExited: if (root.pending !== "") store.setText(root.pending)
    }

    Process {
        id: lister
        command: ["hyprctl", "-j", "monitors", "all"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = [];
                try {
                    list = JSON.parse(text);
                } catch (e) {
                    list = [];
                }
                if (!Array.isArray(list)) list = [];
                root.monitors = list.map(m => ({
                    id: m.id,
                    name: String(m.name || ""),
                    description: String(m.description || ""),
                    make: String(m.make || ""),
                    model: String(m.model || ""),
                    serial: String(m.serial || ""),
                    width: Number(m.width) || 0,
                    height: Number(m.height) || 0,
                    refreshRate: Number(m.refreshRate) || 0,
                    x: Number(m.x) || 0,
                    y: Number(m.y) || 0,
                    scale: Number(m.scale) || 1,
                    transform: Number(m.transform) || 0,
                    disabled: m.disabled === true,
                    mirrorOf: String(m.mirrorOf === undefined ? "none" : m.mirrorOf),
                    modes: (m.availableModes || []).map(root.parseMode).filter(x => x !== null),
                    physicalWidth: Number(m.physicalWidth) || 0,
                    physicalHeight: Number(m.physicalHeight) || 0
                }));
                root.ready = true;
            }
        }
    }

    // The lid first, then the screens: whether the laptop's screen is off
    // because of the lid has to be known when the screens are.
    Process {
        id: lidReader
        command: ["sh", "-c", "cat /proc/acpi/button/lid/*/state 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.lid = /closed/.test(text) ? "closed" : /open/.test(text) ? "open" : "";
                lister.running = true;
            }
        }
    }

    Timer {
        id: refreshTimer
        interval: 120
        onTriggered: lidReader.running = true
    }

    // Read the screens again once Hyprland has applied new settings
    Timer {
        id: afterApply
        interval: 700
        property int round: 0
        onTriggered: {
            root.refresh();
            Hyprland.refreshMonitors();
            if (++round < 3) restart();
            else round = 0;
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const n = event.name;
            if (n.startsWith("monitoradded") || n.startsWith("monitorremoved") || n === "configreloaded")
                root.refresh();
        }
    }

    Component.onCompleted: refresh()
}
