pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Touchpads and mice, for Kirkshell Settings.
//
// Kirkshell's Hyprland config finds them and writes down what each is set
// to ($XDG_RUNTIME_DIR/kirkshell-input.json). Changes are saved where Plasma
// keeps them (kcminputrc, so both sessions share them) and Hyprland applies
// them at once.
Singleton {
    id: root

    readonly property string stateFile: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/kirkshell-input.json"
    // [{ name, id, kind: "touchpad" | "mouse", vendor, product, clickpad,
    //    clicks_ignored, settings: { tap_to_click, ... }, saved: [keys] }]
    property var devices: []
    property bool ready: false
    // Kirkus's "Physical clicks: Ignore" can be changed from here
    property bool kirkusClicks: false
    readonly property var touchpads: devices.filter(d => d.kind === "touchpad")
    readonly property var mice: devices.filter(d => d.kind === "mouse")

    // Changes shown before Hyprland has them: { "<id>/<key>": value }
    property var pending: ({})
    // Being saved: [{ dev, key, value }]
    property var queue: []
    property var inFlight: []

    signal failed(string message)

    // What a setting is now (with changes not applied yet)
    function value(dev, key) {
        if (!dev) return undefined;
        const p = pending[dev.id + "/" + key];
        if (p !== undefined) return p;
        return dev.settings ? dev.settings[key] : undefined;
    }

    // Ask Hyprland to apply the saved settings and write them down again
    function refresh() {
        if (!applier.running) applier.running = true;
        else applyAgain = true;
    }
    property bool applyAgain: false

    // Plasma's name and value for each setting (KWin's kcminputrc keys)
    function kdeEntry(key, v) {
        const bool = x => x ? "true" : "false";
        switch (key) {
        case "enabled": return ["Enabled", bool(v)];
        case "tap_to_click": return ["TapToClick", bool(v)];
        case "tap_and_drag": return ["TapAndDrag", bool(v)];
        case "drag_lock": return ["TapDragLock", bool(v)];
        case "natural_scroll": return ["NaturalScroll", bool(v)];
        case "disable_while_typing": return ["DisableWhileTyping", bool(v)];
        case "left_handed": return ["LeftHanded", bool(v)];
        case "middle_button_emulation": return ["MiddleButtonEmulation", bool(v)];
        case "tap_button_map": return ["LmrTapButtonMap", bool(v === "lmr")];
        case "clickfinger_behavior": return ["ClickMethod", v ? "2" : "1"];
        case "scroll_method": return ["ScrollMethod", ({ "no_scroll": "0", "2fg": "1", "edge": "2", "on_button_down": "4" })[v] || "1"];
        case "accel_profile": return ["PointerAccelerationProfile", v === "flat" ? "1" : "2"];
        case "sensitivity": return ["PointerAcceleration", Number(v).toFixed(3)];
        case "scroll_factor": return ["ScrollFactor", String(Math.round(Number(v) * 100) / 100)];
        }
        return null;
    }

    function set(dev, key, v) {
        if (!dev || !kdeEntry(key, v)) return;
        const id = dev.id + "/" + key;
        const p = Object.assign({}, pending);
        p[id] = v;
        pending = p;
        queue = queue.filter(c => c.dev.id + "/" + c.key !== id).concat([{ dev: dev, key: key, value: v }]);
        writeLater.restart();
    }

    // Saved a moment after the last change, so dragging a slider does not
    // save every step of the way
    Timer {
        id: writeLater
        interval: 250
        onTriggered: root.flush()
    }

    function flush() {
        if (writer.running || queue.length === 0) return;
        const args = [];
        for (const c of queue) {
            const e = kdeEntry(c.key, c.value);
            args.push(String(c.dev.vendor), String(c.dev.product), c.dev.name, e[0], e[1]);
        }
        inFlight = queue;
        queue = [];
        writer.command = ["sh", "-c",
            'while [ "$#" -ge 5 ]; do ' +
            'kwriteconfig6 --file kcminputrc --group Libinput --group "$1" --group "$2" --group "$3" --key "$4" -- "$5" || exit 1; ' +
            'shift 5; done', "sh"].concat(args);
        writer.running = true;
    }

    Process {
        id: writer
        stderr: StdioCollector { id: writeErrors }
        onExited: code => {
            if (code !== 0) {
                root.failed("Could not save the setting" + (writeErrors.text.trim() !== "" ? ": " + writeErrors.text.trim() : "."));
                // show what is really set again
                const p = Object.assign({}, root.pending);
                for (const c of root.inFlight) delete p[c.dev.id + "/" + c.key];
                root.pending = p;
                root.inFlight = [];
            }
            root.refresh();
            if (root.queue.length > 0) writeLater.restart();
        }
    }

    // hyprctl waits for Hyprland to finish, so the file is up to date after
    Process {
        id: applier
        command: ["hyprctl", "dispatch", "kirkshell.apply_input_devices()"]
        onExited: {
            stateView.reload();
            if (root.applyAgain) {
                root.applyAgain = false;
                root.refresh();
            }
        }
    }

    FileView {
        id: stateView
        path: root.stateFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let data = null;
            try {
                data = JSON.parse(text());
            } catch (e) {
                return;
            }
            if (!data || !Array.isArray(data.devices)) return;
            root.devices = data.devices;
            root.kirkusClicks = data.kirkus_clicks === true;
            root.ready = true;
            // what was saved is now what Hyprland reports
            if (root.inFlight.length > 0 && !writer.running) {
                const p = Object.assign({}, root.pending);
                for (const c of root.inFlight)
                    if (!root.queue.some(q => q.dev.id === c.dev.id && q.key === c.key)) delete p[c.dev.id + "/" + c.key];
                root.pending = p;
                root.inFlight = [];
            }
        }
        onLoadFailed: root.ready = true
    }

    // Kirkus's "Physical clicks: Ignore" for a touchpad. Needs the admin
    // password (pkexec), and applies from the next login.
    function setClicksIgnored(dev, ignore) {
        if (!dev || clicker.running) return;
        // The other touchpads are passed on as they are: an earlier Kirkus
        // ignored the clicks of every touchpad at once, and the first change
        // replaces that with a setting for each touchpad it is given.
        const command = ["pkexec", "/usr/local/bin/kirk-touchpad-clicks-apply", "set"];
        const seen = {};
        const add = (d, ign) => {
            const id = d.vendor + ":" + d.product;
            if (seen[id]) return;
            seen[id] = true;
            command.push(String(d.vendor), String(d.product), ign ? "ignore" : "use", d.name);
        };
        add(dev, ignore);
        for (const d of root.touchpads) add(d, d.clicks_ignored === true);
        clicker.command = command;
        clicker.running = true;
    }

    Process {
        id: clicker
        stderr: StdioCollector { id: clickErrors }
        onExited: code => {
            // 126/127: the password was not given
            if (code !== 0 && code !== 126 && code !== 127)
                root.failed("Could not change the physical clicks" + (clickErrors.text.trim() !== "" ? ": " + clickErrors.text.trim() : "."));
            root.refresh();
        }
    }
}
