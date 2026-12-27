import QtQuick
import QtQuick.Layouts
import qs.common
import qs.services

// Displays: turn screens on and off, set their resolution, refresh rate,
// scale and orientation, and arrange them. As in Plasma, new settings go
// back to the old ones after 15 seconds unless you keep them, in case a
// screen ends up showing nothing (the window asks; see SettingsWindow).
Item {
    id: page

    // The window's DropDownLayer, for the choice boxes
    property Item popupLayer: null

    // The settings being edited, by screen:
    // { name, enabled, w, h, r, scale, transform, mirror, x, y }
    property var draft: ({})
    // As they were when last read: for Reset, and to go back after Apply
    property var before: ({})
    // Connected screens, in order, and what Hyprland says about them
    property var keys: []
    property var monitorsByKey: ({})
    property string selected: ""
    // Bumped whenever the draft changes, to update what shows it
    property int rev: 0

    // After Apply: asking whether to keep the new settings
    property bool confirming: false
    property int countdown: 15
    property var revertData: null
    property string message: ""

    readonly property bool lidClosed: Displays.lid === "closed"
    readonly property bool dirty: {
        rev;
        return JSON.stringify(draft) !== JSON.stringify(before);
    }
    readonly property var sel: {
        rev;
        return draft[selected] || null;
    }
    readonly property var selMonitor: monitorsByKey[selected] || null

    function clone(o) {
        return JSON.parse(JSON.stringify(o));
    }

    // ------------------------------------------------------------ reading

    function load() {
        const mons = Displays.monitors;
        const names = Displays.screenKeys(mons);
        const byId = {};
        const byKey = {};
        const list = [];
        const d = {};
        for (const m of mons) byId[String(m.id)] = m;
        for (const m of mons) {
            const key = names[m.name];
            byKey[key] = m;
            list.push(key);
            const sv = Displays.saved.outputs[key];
            const has = sv && typeof sv === "object";
            const lidOff = Displays.isInternal(m.name) && lidClosed && m.disabled;
            const on = has ? sv.enabled !== false : (!m.disabled || lidOff);

            let mode = null;
            if (!m.disabled && m.width > 0)
                mode = { w: m.width, h: m.height, r: Math.round(m.refreshRate * 100) / 100 };
            else if (has && Displays.parseMode(sv.mode))
                mode = Displays.parseMode(sv.mode);
            else if (m.modes.length > 0)
                mode = m.modes[0];
            else
                mode = { w: m.width || 1920, h: m.height || 1080, r: 60 };
            if (!mode.r) {
                const same = m.modes.filter(x => x.w === mode.w && x.h === mode.h);
                mode.r = same.length > 0 ? same[0].r : 60;
            }

            let scale = !m.disabled ? m.scale : (has && typeof sv.scale === "number" ? sv.scale : 1);
            scale = Math.round(scale * 120) / 120 || 1;
            const transform = !m.disabled ? m.transform : (has && typeof sv.transform === "number" ? sv.transform : 0);
            let mirror = "";
            if (m.mirrorOf !== "none" && byId[m.mirrorOf]) mirror = names[byId[m.mirrorOf].name];
            else if (m.disabled && has && typeof sv.mirror === "string") mirror = sv.mirror;

            d[key] = {
                name: m.name,
                enabled: on,
                w: mode.w,
                h: mode.h,
                r: mode.r,
                scale: scale,
                transform: transform,
                mirror: mirror,
                x: m.x,
                y: m.y
            };
        }
        // the laptop's own screen first, then from left to right
        list.sort((a, b) => {
            const ia = Displays.isInternal(d[a].name) ? 0 : 1;
            const ib = Displays.isInternal(d[b].name) ? 0 : 1;
            if (ia !== ib) return ia - ib;
            return (d[a].x - d[b].x) || (d[a].y - d[b].y);
        });
        draft = d;
        before = clone(d);
        monitorsByKey = byKey;
        keys = list;
        if (!d[selected]) selected = list.length > 0 ? list[0] : "";
        rev++;
    }

    // Read again when the screens change, unless you are in the middle of
    // changing something (then only when a screen was plugged in or out).
    Connections {
        target: Displays
        function onMonitorsChanged() {
            const names = Displays.screenKeys(Displays.monitors);
            const now = Displays.monitors.map(m => names[m.name]).sort().join("\n");
            if (!page.dirty || now !== page.keys.slice().sort().join("\n")) page.load();
        }
        function onSavedChanged() {
            if (!page.dirty) page.load();
        }
        function onLidChanged() {
            if (!page.dirty) page.load();
        }
        function onFailed(message) {
            page.message = message;
        }
    }

    Component.onCompleted: {
        Displays.refresh();
        if (Displays.ready) load();
    }

    // ------------------------------------------------------------ helpers

    function labelFor(key) {
        const m = monitorsByKey[key];
        if (!m) return key;
        if (Displays.isInternal(m.name)) return "Built-in screen";
        return m.model !== "" ? m.model : m.name;
    }

    // The connector ("DP-1"), unless the screen goes by that already
    function portOf(key) {
        const m = monitorsByKey[key];
        return m && m.name !== labelFor(key) ? m.name : "";
    }

    function isInternal(key) {
        return !!draft[key] && Displays.isInternal(draft[key].name);
    }

    // Size on the desktop: pixels divided by the scale, turned with the screen
    function logical(s) {
        let w = Math.round(s.w / s.scale), h = Math.round(s.h / s.scale);
        if (s.transform % 2 === 1) [w, h] = [h, w];
        return { w: w, h: h };
    }

    // Screens that will be on: the same rules as Kirkshell's Hyprland config
    // (the lid closed with another screen on turns the laptop's screen off,
    // and at least one screen stays on)
    function onKeys(d) {
        const ks = keys.filter(k => !!d[k]);
        const want = {};
        let others = 0;
        for (const k of ks) {
            want[k] = d[k].enabled;
            if (want[k] && !Displays.isInternal(d[k].name)) others++;
        }
        if (lidClosed && others > 0)
            for (const k of ks)
                if (Displays.isInternal(d[k].name)) want[k] = false;
        if (!ks.some(k => want[k]))
            for (const k of ks) want[k] = true;
        return ks.filter(k => want[k]);
    }

    function mirroring(d, k, on) {
        const m = d[k].mirror;
        return m !== "" && m !== k && on.indexOf(m) >= 0 && d[m] && d[m].mirror === "";
    }

    // Screens that are on and show their own desktop: the ones arranged
    function placedKeys(d) {
        const on = onKeys(d);
        return on.filter(k => !mirroring(d, k, on));
    }

    function rect(d, k) {
        const l = logical(d[k]);
        return { x: d[k].x, y: d[k].y, w: l.w, h: l.h };
    }

    function overlaps(a, b) {
        return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
    }

    // Line up with the other screen's edges (or its middle, when very near)
    function magnet(v, start, end, size, other) {
        const targets = [[start, size * 0.12], [end - size, size * 0.12], [start + (other - size) / 2, size * 0.04]];
        let best = v, bestD = Infinity;
        for (const [t, reach] of targets) {
            const dist = Math.abs(v - t);
            if (dist <= reach && dist < bestD) {
                bestD = dist;
                best = t;
            }
        }
        return best;
    }

    // Where a screen goes: next to one of the others, overlapping none, as
    // close as can be to where it was put, lined up with an edge when near.
    function snap(s, others) {
        if (others.length === 0) return { x: 0, y: 0 };
        let best = null, bestD = Infinity;
        const tryAt = (x, y) => {
            const r = { x: Math.round(x), y: Math.round(y), w: s.w, h: s.h };
            for (const o of others)
                if (overlaps(r, o)) return;
            const dist = Math.hypot(r.x - s.x, r.y - s.y);
            if (dist < bestD) {
                bestD = dist;
                best = r;
            }
        };
        for (const o of others) {
            for (const x of [o.x - s.w, o.x + o.w]) {
                const y = Math.max(o.y - s.h + 1, Math.min(o.y + o.h - 1, s.y));
                tryAt(x, magnet(y, o.y, o.y + o.h, s.h, o.h));
            }
            for (const y of [o.y - s.h, o.y + o.h]) {
                const x = Math.max(o.x - s.w + 1, Math.min(o.x + o.w - 1, s.x));
                tryAt(magnet(x, o.x, o.x + o.w, s.w, o.w), y);
            }
        }
        if (!best) best = { x: Math.max(...others.map(o => o.x + o.w)), y: Math.min(...others.map(o => o.y)) };
        return { x: best.x, y: best.y };
    }

    // Make the screens that are on touch without overlapping: `first` (the
    // one just moved) stays where it is, the others follow from left to right.
    function relayout(d, first) {
        const ks = placedKeys(d);
        if (ks.length === 0) return;
        const rects = {};
        for (const k of ks) rects[k] = rect(d, k);
        const order = ks.slice().sort((a, b) => (rects[a].x - rects[b].x) || (rects[a].y - rects[b].y));
        if (first && rects[first]) {
            order.splice(order.indexOf(first), 1);
            order.unshift(first);
        }
        const placed = [];
        for (const k of order) {
            const r = rects[k];
            if (placed.length > 0) {
                const p = snap(r, placed);
                r.x = p.x;
                r.y = p.y;
            }
            placed.push(r);
        }
        const minX = Math.min(...placed.map(r => r.x));
        const minY = Math.min(...placed.map(r => r.y));
        for (const k of ks) {
            d[k].x = rects[k].x - minX;
            d[k].y = rects[k].y - minY;
        }
    }

    // ------------------------------------------------------------ changes

    function update(key, fields) {
        const d = clone(draft);
        const s = d[key];
        if (!s) return;
        const setBefore = Displays.layoutKey(onKeys(d));
        const wasPlaced = placedKeys(d).indexOf(key) >= 0;
        for (const f in fields) s[f] = fields[f];
        // a scale that fits the new resolution
        if (fields.w !== undefined || fields.h !== undefined) s.scale = Displays.fitScale(s.w, s.h, s.scale) || 1;
        // nothing may show the same as a screen that is off or itself a copy
        for (const k of keys)
            if (d[k] && d[k].mirror !== "" && (!d[d[k].mirror] || !d[d[k].mirror].enabled || d[d[k].mirror].mirror !== "")) d[k].mirror = "";
        // Other screens on now: arranged as they were the last time these
        // screens were on together, or with a screen that comes on to the
        // right of the others.
        const on = onKeys(d);
        const setKey = Displays.layoutKey(on);
        const layout = setKey !== setBefore ? Displays.saved.layouts[setKey] : null;
        if (layout && typeof layout === "object") {
            for (const k of on) {
                const p = layout[k];
                if (p && typeof p.x === "number" && typeof p.y === "number") {
                    d[k].x = p.x;
                    d[k].y = p.y;
                }
            }
        } else if (!wasPlaced && placedKeys(d).indexOf(key) >= 0) {
            const others = placedKeys(d).filter(k => k !== key).map(k => rect(d, k));
            if (others.length > 0) {
                s.x = Math.max(...others.map(o => o.x + o.w));
                s.y = Math.min(...others.map(o => o.y));
            }
        }
        relayout(d, null);
        draft = d;
        rev++;
    }

    function dropped(key, x, y) {
        const d = clone(draft);
        if (!d[key]) return;
        const r = rect(d, key);
        const others = placedKeys(d).filter(k => k !== key).map(k => rect(d, k));
        const p = snap({ x: Math.round(x), y: Math.round(y), w: r.w, h: r.h }, others);
        d[key].x = p.x;
        d[key].y = p.y;
        relayout(d, key);
        draft = d;
        rev++;
    }

    function reset() {
        draft = clone(before);
        rev++;
    }

    // ------------------------------------------------------------ saving

    function settingsFrom(state) {
        const data = clone(Displays.saved);
        if (!data.outputs || typeof data.outputs !== "object") data.outputs = {};
        if (!data.layouts || typeof data.layouts !== "object") data.layouts = {};
        for (const k of keys) {
            const s = state[k];
            const m = monitorsByKey[k];
            if (!s) continue;
            data.outputs[k] = {
                name: s.name,
                description: m ? m.description : "",
                enabled: s.enabled,
                mode: `${s.w}x${s.h}@${s.r.toFixed(2)}`,
                scale: s.scale,
                transform: s.transform,
                mirror: s.mirror
            };
        }
        const on = onKeys(state);
        const layout = {};
        for (const k of on)
            if (!mirroring(state, k, on)) layout[k] = { x: state[k].x, y: state[k].y };
        data.layouts[Displays.layoutKey(on)] = layout;
        return data;
    }

    function apply() {
        if (!dirty || confirming) return;
        message = "";
        revertData = settingsFrom(before);
        const data = settingsFrom(draft);
        before = clone(draft);
        rev++;
        Displays.save(data);
        countdown = 15;
        confirming = true;
        tick.restart();
    }

    function keep() {
        confirming = false;
        tick.stop();
        revertData = null;
    }

    function revert() {
        tick.stop();
        confirming = false;
        if (revertData) Displays.save(revertData);
        revertData = null;
        message = "The previous display settings are back.";
    }

    Timer {
        id: tick
        interval: 1000
        repeat: true
        onTriggered: {
            page.countdown--;
            if (page.countdown <= 0) page.revert();
        }
    }

    // (the word on the last change goes with the next one)
    onDirtyChanged: if (dirty) message = ""

    // The window closed while asking: go back, as when the time runs out
    function closing() {
        if (confirming) revert();
    }
    Component.onDestruction: if (confirming) revert()

    // ------------------------------------------------------------ choices

    function aspect(w, h) {
        const known = [[16, 9], [16, 10], [4, 3], [5, 4], [3, 2], [21, 9], [32, 9]];
        for (const a of known)
            if (Math.abs(w / h - a[0] / a[1]) < 0.025) return ` (${a[0]}:${a[1]})`;
        return "";
    }

    readonly property var resolutionOptions: {
        const m = selMonitor, s = sel;
        if (!m || !s) return [];
        const seen = {}, out = [];
        const add = (w, h) => {
            if (seen[w + "x" + h]) return;
            seen[w + "x" + h] = true;
            out.push({ text: `${w} × ${h}` + aspect(w, h), value: { w: w, h: h } });
        };
        for (const x of m.modes) add(x.w, x.h);
        add(s.w, s.h);
        out.sort((a, b) => (b.value.w * b.value.h - a.value.w * a.value.h) || (b.value.w - a.value.w));
        return out;
    }

    function hz(r) {
        return `${Number(r.toFixed(2))} Hz`;
    }

    readonly property var refreshOptions: {
        const m = selMonitor, s = sel;
        if (!m || !s) return [];
        const rates = m.modes.filter(x => x.w === s.w && x.h === s.h).map(x => x.r);
        if (rates.indexOf(s.r) < 0) rates.push(s.r);
        return Array.from(new Set(rates)).sort((a, b) => b - a).map(r => ({ text: hz(r), value: r }));
    }

    readonly property var scaleOptions: {
        const s = sel;
        if (!s) return [];
        const seen = {}, out = [];
        const add = v => {
            if (v === null || v === undefined) return;
            const k = Math.round(v * 120);
            if (seen[k]) return;
            seen[k] = true;
            out.push({ text: Math.round(k / 1.2) + "%", value: k / 120 });
        };
        for (const v of [1, 1.25, 1.5, 1.75, 2, 2.25, 2.5, 2.75, 3]) add(Displays.fitScale(s.w, s.h, v));
        add(s.scale);
        out.sort((a, b) => a.value - b.value);
        return out;
    }

    readonly property var orientationOptions: {
        const out = [
            { text: "Landscape", value: 0 },
            { text: "Portrait", value: 1 },
            { text: "Landscape, upside down", value: 2 },
            { text: "Portrait, upside down", value: 3 }
        ];
        if (sel && sel.transform >= 4) out.push({ text: "Flipped (from your own settings)", value: sel.transform });
        return out;
    }

    readonly property var mirrorOptions: {
        rev;
        const out = [{ text: "Its own desktop", value: "" }];
        for (const k of keys)
            if (k !== selected && draft[k] && draft[k].enabled && draft[k].mirror === "")
                out.push({ text: "The same as " + labelFor(k), value: k });
        return out;
    }

    readonly property int screensOn: {
        rev;
        return keys.filter(k => draft[k] && draft[k].enabled).length;
    }

    readonly property var arrangement: {
        rev;
        if (keys.length === 0) return [];
        const out = [];
        for (const k of placedKeys(draft)) {
            const r = rect(draft, k);
            out.push({ key: k, label: labelFor(k), detail: [portOf(k), `${r.w} × ${r.h}`].filter(t => t !== "").join(" · "), x: r.x, y: r.y, w: r.w, h: r.h });
        }
        return out;
    }

    readonly property bool selOffByLid: {
        rev;
        return !!sel && sel.enabled && isInternal(selected) && onKeys(draft).indexOf(selected) < 0;
    }

    readonly property bool hasLaptopScreen: {
        rev;
        return keys.some(k => isInternal(k));
    }

    // ------------------------------------------------------------ the page

    ColumnLayout {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: 26
        anchors.bottomMargin: 18
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - 64, 840)
        spacing: 14

        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            spacing: 4

            KText {
                Layout.fillWidth: true
                text: "Displays"
                font.pointSize: Theme.titleFontSize
                font.weight: Font.DemiBold
            }
            KText {
                Layout.fillWidth: true
                text: page.arrangement.length > 1 ? "Drag the screens to arrange them. Click one to change it."
                                                  : "Resolution, scale and which screens are on."
                color: Theme.textMuted
            }
        }

        // The screens, arranged
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 210
            radius: Theme.cardRadius
            color: Theme.window
            border.width: 1
            border.color: Theme.edge

            Arrangement {
                anchors.fill: parent
                screens: page.arrangement
                selected: page.selected
                onPicked: key => page.selected = key
                onDropped: (key, x, y) => page.dropped(key, x, y)
            }

            KText {
                anchors.centerIn: parent
                visible: page.keys.length === 0
                text: Displays.ready ? "No screens found" : "Looking for screens…"
                color: Theme.textMuted
            }
        }

        Flickable {
            id: flick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: inner.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: inner
                width: flick.width
                spacing: 12

                // All connected screens, on or off: pick one to change it
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    visible: page.keys.length > 1

                    Repeater {
                        model: page.keys

                        IconButton {
                            required property string modelData
                            readonly property var s: { page.rev; return page.draft[modelData]; }

                            flat: false
                            checked: page.selected === modelData
                            icon: page.isInternal(modelData) ? "laptop" : "monitor"
                            iconSize: 18
                            text: page.labelFor(modelData) + (s && !s.enabled ? " (off)" : "")
                            onClicked: page.selected = modelData
                        }
                    }
                }

                // The chosen screen's settings
                Card {
                    visible: page.sel !== null

                    SwitchRow {
                        title: page.selected === "" ? "" : page.labelFor(page.selected)
                        note: {
                            const m = page.selMonitor;
                            const what = m ? [m.make, m.model].filter(x => x !== "").join(" ") : "";
                            const state = !page.sel ? "" : !page.sel.enabled ? "Off"
                                : page.selOffByLid ? "On (off while the lid is closed)"
                                : page.screensOn <= 1 ? "The only screen on" : "On";
                            return [what, page.portOf(page.selected), state].filter(x => x !== "").join("  ·  ");
                        }
                        checked: !!page.sel && page.sel.enabled
                        // one screen always stays on
                        enabled: !(page.sel && page.sel.enabled && page.screensOn <= 1)
                        dimWords: false
                        onToggled: on => page.update(page.selected, { enabled: on })
                    }

                    ChoiceRow {
                        title: "Show"
                        visible: page.keys.length > 1
                        enabled: !!page.sel && page.sel.enabled
                        popupLayer: page.popupLayer
                        options: page.mirrorOptions
                        value: page.sel ? page.sel.mirror : ""
                        onActivated: v => page.update(page.selected, { mirror: v })
                    }

                    ChoiceRow {
                        title: "Resolution"
                        enabled: !!page.sel && page.sel.enabled
                        popupLayer: page.popupLayer
                        options: page.resolutionOptions
                        value: page.sel ? { w: page.sel.w, h: page.sel.h } : null
                        onActivated: v => {
                            const rates = page.selMonitor ? page.selMonitor.modes.filter(x => x.w === v.w && x.h === v.h).map(x => x.r) : [];
                            const r = rates.indexOf(page.sel.r) >= 0 ? page.sel.r : (rates.length > 0 ? Math.max(...rates) : page.sel.r);
                            page.update(page.selected, { w: v.w, h: v.h, r: r });
                        }
                    }

                    ChoiceRow {
                        title: "Refresh rate"
                        enabled: !!page.sel && page.sel.enabled
                        popupLayer: page.popupLayer
                        options: page.refreshOptions
                        value: page.sel ? page.sel.r : 0
                        onActivated: v => page.update(page.selected, { r: v })
                    }

                    ChoiceRow {
                        title: "Scale"
                        note: {
                            if (!page.sel || !page.sel.enabled) return "";
                            const l = page.logical(page.sel);
                            return `Looks like ${l.w} × ${l.h}`;
                        }
                        enabled: !!page.sel && page.sel.enabled
                        popupLayer: page.popupLayer
                        options: page.scaleOptions
                        value: page.sel ? page.sel.scale : 1
                        onActivated: v => page.update(page.selected, { scale: v })
                    }

                    ChoiceRow {
                        title: "Orientation"
                        enabled: !!page.sel && page.sel.enabled
                        popupLayer: page.popupLayer
                        options: page.orientationOptions
                        value: page.sel ? page.sel.transform : 0
                        onActivated: v => page.update(page.selected, { transform: v })
                    }
                }

                Note {
                    Layout.leftMargin: 4
                    visible: page.hasLaptopScreen && Displays.lid !== ""
                    text: "Closing the lid while another screen is on turns the built-in screen off and keeps the others on. Opening it turns the built-in screen back on."
                }
            }
        }

        // Reset and Apply
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            KText {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: page.message
                color: Theme.textMuted
            }

            KButton {
                text: "Reset"
                enabled: page.dirty && !page.confirming
                onClicked: page.reset()
            }

            KButton {
                text: "Apply"
                primary: true
                enabled: page.dirty && !page.confirming
                onClicked: page.apply()
            }
        }
    }

    // Where in a long list of settings you are
    Rectangle {
        visible: flick.contentHeight > flick.height
        anchors.right: parent.right
        anchors.rightMargin: 3
        y: flick.parent.y + flick.y + (flick.height - height) * (flick.contentY / Math.max(1, flick.contentHeight - flick.height))
        width: 4
        height: Math.max(30, flick.height * flick.height / Math.max(1, flick.contentHeight))
        radius: 2
        color: Theme.alpha(Theme.text, 0.25)
    }
}
