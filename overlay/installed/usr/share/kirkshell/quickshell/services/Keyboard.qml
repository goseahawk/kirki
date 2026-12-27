pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Keyboard layouts and typing, for Kirkshell Settings and the panel.
//
// They are kept where Plasma keeps them (kxkbrc and kcminputrc), so both
// sessions share them. Kirkshell's Hyprland config reads them from there,
// and uses them again at once when they change here.
Singleton {
    id: root

    // ---- In use now, as Hyprland says (for the panel)

    // Layout codes ("us", "de"), the variants and the one in use
    property var activeLayouts: []
    property var activeVariants: []
    property int activeIndex: 0
    // Its name, e.g. "English (US)"
    property string activeName: ""
    readonly property string activeLabel: activeLayouts[activeIndex] || ""

    function next() {
        switcher.command = ["hyprctl", "switchxkblayout", "all", "next"];
        switcher.running = true;
    }

    function previous() {
        switcher.command = ["hyprctl", "switchxkblayout", "all", "prev"];
        switcher.running = true;
    }

    Process {
        id: switcher
    }

    function refreshActive() {
        if (!devices.running) devices.running = true;
    }

    Process {
        id: devices
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                let kbs = [];
                try {
                    kbs = JSON.parse(text).keyboards || [];
                } catch (e) {
                    return;
                }
                // the keyboard typed on last, not a virtual one if possible
                const real = kbs.filter(k => !/virtual/i.test(k.name || ""));
                const kb = real.find(k => k.main) || kbs.find(k => k.main) || real[0] || kbs[0];
                if (!kb) return;
                root.activeLayouts = String(kb.layout || "").split(",").map(s => s.trim()).filter(s => s !== "");
                root.activeVariants = String(kb.variant || "").split(",").map(s => s.trim());
                root.activeIndex = Math.max(0, Number(kb.active_layout_index) || 0);
                root.activeName = kb.active_keymap || "";
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activelayout" || event.name === "configreloaded") refreshLater.restart();
        }
    }

    // (each keyboard says when it changes layout: ask once)
    Timer {
        id: refreshLater
        interval: 60
        onTriggered: root.refreshActive()
    }

    Component.onCompleted: refreshActive()

    // ---- Saved settings (for Kirkshell Settings: call load() first)

    // The layouts, the first one used when you log in:
    // [{ layout: "us", variant: "", label: "" }]
    property var layouts: []
    // XKB options in use (kb_options), e.g. ["grp:alt_shift_toggle"]
    property var options: []
    // Milliseconds before a held key repeats, and repeats a second
    property int repeatDelay: 600
    property int repeatRate: 25
    property bool repeat: true
    property bool numLock: false
    property bool loaded: false
    // The keys that switch layouts (an XKB "grp:" option), if any
    readonly property string switchKey: options.find(o => o.startsWith("grp:")) || ""

    signal failed(string message)

    function load() {
        wantList = true;
        if (!reader.running) reader.running = true;
    }

    Process {
        id: reader
        command: ["sh", "-c",
            'r() { printf "%s/%s\\t%s\\n" "$1" "$3" "$(kreadconfig6 --file "$1" --group "$2" --key "$3")"; }; ' +
            'for k in Use LayoutList VariantList DisplayNames Options ResetOldOptions; do r kxkbrc Layout "$k"; done; ' +
            'for k in RepeatDelay RepeatRate KeyRepeat NumLock; do r kcminputrc Keyboard "$k"; done']
        stdout: StdioCollector {
            onStreamFinished: root.parseSaved(text)
        }
    }

    function parseSaved(text) {
        const v = {};
        for (const line of text.split("\n")) {
            const tab = line.indexOf("\t");
            if (tab > 0) v[line.slice(0, tab)] = line.slice(tab + 1).trim();
        }
        let list = [];
        if (v["kxkbrc/Use"] === "true") {
            const variants = (v["kxkbrc/VariantList"] || "").split(",");
            const labels = (v["kxkbrc/DisplayNames"] || "").split(",");
            (v["kxkbrc/LayoutList"] || "").split(",").forEach((code, i) => {
                code = code.trim();
                if (code !== "")
                    list.push({ layout: code, variant: (variants[i] || "").trim(), label: (labels[i] || "").trim() });
            });
        }
        // Nothing saved: what Hyprland uses (its own default is "us")
        if (list.length === 0)
            list = activeLayouts.length > 0
                   ? activeLayouts.map((code, i) => ({ layout: code, variant: activeVariants[i] || "", label: "" }))
                   : [{ layout: "us", variant: "", label: "" }];
        layouts = list;
        // Plasma only uses its options with "ResetOldOptions"
        options = v["kxkbrc/ResetOldOptions"] === "true"
                  ? (v["kxkbrc/Options"] || "").split(",").map(s => s.trim()).filter(s => s !== "") : [];
        repeatDelay = Math.round(parseFloat(v["kcminputrc/RepeatDelay"])) || 600;
        repeatRate = Math.round(parseFloat(v["kcminputrc/RepeatRate"])) || 25;
        repeat = v["kcminputrc/KeyRepeat"] !== "nothing";
        // Plasma: 0 turns it on, 1 off, 2 leaves it as it is
        numLock = v["kcminputrc/NumLock"] === "0";
        loaded = true;
    }

    // ---- Changing them

    function key(l) {
        return l.variant ? l.layout + "(" + l.variant + ")" : l.layout;
    }

    function nameOf(l) {
        return names[key(l)] || names[l.layout] || key(l);
    }

    function labelOf(l) {
        return l.label || l.layout;
    }

    function has(l) {
        return layouts.some(x => x.layout === l.layout && (x.variant || "") === (l.variant || ""));
    }

    function setLayouts(list) {
        layouts = list;
        save("kxkbrc", "Layout", "Use", "true");
        save("kxkbrc", "Layout", "LayoutList", list.map(l => l.layout).join(","));
        save("kxkbrc", "Layout", "VariantList", list.map(l => l.variant || "").join(","));
        const labels = list.map(l => l.label || "");
        save("kxkbrc", "Layout", "DisplayNames", labels.some(x => x !== "") ? labels.join(",") : "");
    }

    function addLayout(l) {
        if (has(l)) return;
        setLayouts(layouts.concat([{ layout: l.layout, variant: l.variant || "", label: "" }]));
    }

    function removeLayout(i) {
        if (layouts.length <= 1 || i < 0 || i >= layouts.length) return;
        const list = layouts.slice();
        list.splice(i, 1);
        setLayouts(list);
    }

    function moveLayout(i, delta) {
        const j = i + delta;
        if (i < 0 || j < 0 || i >= layouts.length || j >= layouts.length) return;
        const list = layouts.slice();
        const l = list[i];
        list[i] = list[j];
        list[j] = l;
        setLayouts(list);
    }

    // opt: an XKB "grp:" option, or "" for none
    function setSwitchKey(opt) {
        const list = options.filter(o => !o.startsWith("grp:"));
        if (opt !== "") list.push(opt);
        options = list;
        save("kxkbrc", "Layout", "ResetOldOptions", "true");
        save("kxkbrc", "Layout", "Options", list.join(","));
    }

    function setRepeat(on) {
        repeat = on;
        save("kcminputrc", "Keyboard", "KeyRepeat", on ? "repeat" : "nothing");
    }

    function setRepeatDelay(ms) {
        repeatDelay = ms;
        save("kcminputrc", "Keyboard", "RepeatDelay", ms);
    }

    function setRepeatRate(rate) {
        repeatRate = rate;
        save("kcminputrc", "Keyboard", "RepeatRate", rate);
    }

    function setNumLock(on) {
        numLock = on;
        save("kcminputrc", "Keyboard", "NumLock", on ? "0" : "2");
    }

    // To save: [[file, group, key, value]]
    property var queue: []

    function save(file, group, key, value) {
        queue = queue.filter(e => !(e[0] === file && e[1] === group && e[2] === key))
                     .concat([[file, group, key, String(value)]]);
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
        if (queue.length === 0) return;
        if (writer.running) {
            writeLater.restart();
            return;
        }
        const args = [];
        for (const e of queue) args.push(e[0], e[1], e[2], e[3]);
        queue = [];
        writer.command = ["sh", "-c",
            'while [ "$#" -ge 4 ]; do kwriteconfig6 --file "$1" --group "$2" --key "$3" -- "$4" || exit 1; shift 4; done',
            "sh"].concat(args);
        writer.running = true;
    }

    Process {
        id: writer
        stderr: StdioCollector { id: writeErrors }
        onExited: code => {
            if (code !== 0)
                root.failed("Could not save the setting" + (writeErrors.text.trim() !== "" ? ": " + writeErrors.text.trim() : "."));
            root.apply();
        }
    }

    // Hyprland uses the saved settings (hyprctl waits for it to finish)
    function apply() {
        if (!applier.running) applier.running = true;
        else applyAgain = true;
    }
    property bool applyAgain: false

    Process {
        id: applier
        command: ["hyprctl", "dispatch", "kirkshell.apply_keyboard()"]
        onExited: {
            root.refreshActive();
            if (root.applyAgain) {
                root.applyAgain = false;
                root.apply();
            }
        }
    }

    // ---- Every layout there is (read when Kirkshell Settings needs them)

    // [{ layout, variant, name }], by name
    property var all: []
    // "us" and "us(dvorak)" to their names
    property var names: ({})
    property bool wantList: false

    FileView {
        path: root.wantList ? "/usr/share/X11/xkb/rules/evdev.lst" : ""
        printErrors: false
        onLoaded: root.parseList(text())
    }

    // xkeyboard-config's list: "! layout" lines are "  us   English (US)",
    // "! variant" ones "  dvorak   us: English (Dvorak)"
    function parseList(text) {
        const list = [];
        const n = {};
        let section = "";
        for (const line of text.split("\n")) {
            if (line.startsWith("!")) {
                section = line.slice(1).trim();
                continue;
            }
            if (section === "layout") {
                const m = line.match(/^\s+(\S+)\s+(.+)$/);
                if (!m) continue;
                n[m[1]] = m[2].trim();
                list.push({ layout: m[1], variant: "", name: m[2].trim() });
            } else if (section === "variant") {
                const m = line.match(/^\s+(\S+)\s+([^\s:]+):\s+(.+)$/);
                if (!m) continue;
                n[m[2] + "(" + m[1] + ")"] = m[3].trim();
                list.push({ layout: m[2], variant: m[1], name: m[3].trim() });
            }
        }
        list.sort((a, b) => a.name.localeCompare(b.name));
        names = n;
        all = list;
    }
}
