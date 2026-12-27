pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common

// The window overview (swipe three or four fingers up, or Meta+W): each
// screen's windows move apart until all of them can be seen; click one to
// bring it forward. Kirkshell's Hyprland config sends the swipe as it
// happens and where the windows are (hypr/kirkshell/overview.lua);
// quickshell/overview draws it.
Singleton {
    id: root

    // How far the fingers go to open it all the way (touchpad units, as
    // Hyprland counts them; switching desktops takes 300)
    readonly property real distance: 260

    // On the screens: from the start of a swipe to the end of going back
    property bool active: false
    // 0: the windows where they are; 1: side by side
    property real progress: 0
    // Where it is going: 1 open, 0 closed, -1 following the fingers
    property int heading: -1
    // Open, or opening by itself: keys and clicks work
    readonly property bool open: active && heading === 1
    // Open and still: the pictures of the windows show what they show now
    readonly property bool settled: open && !anim.running && progress >= 1
    // The windows, bottom to top: { address, monitor, x, y, w, h, toplevel }
    property var items: []
    // The pictures of the windows are in (or took too long): until then the
    // windows stay where they are
    property bool ready: false
    // Pictures still coming, and screens not drawn yet (counted by
    // quickshell/overview)
    property int waiting: 0
    // The window that was clicked (drawn over the others on the way back)
    property string picked: ""
    // Each screen's desktop picture (from the wallpaper), by screen name, with
    // the size it was loaded in, and the dark version of it, if there is one,
    // for the lock and login screens
    property var wallpapers: ({})
    property var wallpaperSizes: ({})
    property var darkWallpapers: ({})

    // The swipe going on
    property bool tracking: false
    property bool dragging: false
    property real base: 0
    property real startedAt: 0
    property real moved: 0
    property var samples: []

    function setWallpaper(name, file, size, dark) {
        const add = (all, value) => Object.assign({}, all, { [name]: value });
        // (the size first, or the picture would be loaded in the old one)
        wallpaperSizes = add(wallpaperSizes, Qt.size(size.width, size.height));
        wallpapers = add(wallpapers, file);
        darkWallpapers = add(darkWallpapers, dark);
    }

    // address:screen:x:y:width:height;... (from overview.lua)
    function parse(list) {
        const out = [];
        const tops = Hyprland.toplevels.values;
        for (const part of (list || "").split(";")) {
            const f = part.split(":");
            if (f.length < 6) continue;
            const address = f[0].replace(/^0x/, "");
            const t = tops.find(t => t.address === address);
            const w = Number(f[4]);
            const h = Number(f[5]);
            if (!t || Tasks.windows.indexOf(t) < 0 || !(w > 0 && h > 0)) continue;
            out.push({ address: address, monitor: f[1], x: Number(f[2]), y: Number(f[3]), w: w, h: h, toplevel: t });
        }
        return out;
    }

    function show(list) {
        anim.stop();
        Ui.close();
        picked = "";
        ready = false;
        waiting = 0;
        progress = 0;
        active = true;
        items = parse(list);
        readyTimer.restart();
        Qt.callLater(root.checkReady);
    }

    function hide() {
        anim.stop();
        readyTimer.stop();
        active = false;
        heading = -1;
        tracking = false;
        dragging = false;
        items = [];
        ready = false;
        waiting = 0;
        picked = "";
        progress = 0;
    }

    function checkReady() {
        if (active && !ready && waiting <= 0) ready = true;
    }

    onWaitingChanged: if (waiting <= 0) Qt.callLater(root.checkReady)
    // (opening by itself waits for the pictures)
    onReadyChanged: if (ready && heading === 1 && !anim.running) go(1, 0)

    Timer {
        id: readyTimer
        interval: 250
        onTriggered: if (root.active) root.ready = true
    }

    // A swipe starts ("up" or "down")
    function begin(direction, list) {
        tracking = false;
        if (Session.locked) return;
        if (direction === "up") {
            if (active && heading === 1 && progress >= 1) return;
            if (!active) show(list);
        } else if (!active) {
            return;
        }
        anim.stop();
        heading = -1;
        tracking = true;
        dragging = true;
        base = progress;
        startedAt = progress;
        moved = 0;
        samples = [];
    }

    // How far the fingers have gone (up is below 0), and when (ms)
    function move(total, time) {
        if (!tracking) return;
        moved = total;
        samples.push({ t: time, d: total });
        if (samples.length > 12) samples.shift();
        // (it stays where it is until the pictures are in, then follows
        // the fingers from there)
        if (!ready) {
            base = progress + total / distance;
            return;
        }
        progress = Math.max(0, Math.min(1, base - total / distance));
    }

    // The fingers are lifted: open or close, carrying on at their speed
    function end(cancelled, time) {
        if (!tracking) return;
        tracking = false;
        dragging = false;
        // (speed over the last 80 ms, opening above 0; none when the fingers
        // had stopped)
        let speed = 0;
        const last = samples[samples.length - 1];
        if (last && time - last.t < 80) {
            let first = last;
            for (let i = samples.length - 1; i >= 0 && last.t - samples[i].t <= 80; i--)
                first = samples[i];
            if (last.t > first.t) speed = -(last.d - first.d) / (last.t - first.t) / distance;
        }
        const at = ready ? progress : Math.max(0, Math.min(1, startedAt - moved / distance));
        let target = startedAt >= 0.5 ? 1 : 0;
        if (!cancelled) target = speed > 0.0008 ? 1 : speed < -0.0008 ? 0 : at >= 0.5 ? 1 : 0;
        go(target, speed);
    }

    // Go to 1 (open) or 0 (closed), starting at "speed" (progress per ms)
    function go(target, speed) {
        heading = target;
        if (target === 1 && !ready) return;
        anim.stop();
        const left = Math.abs(target - progress);
        if (left < 0.001 || Theme.animationFactor <= 0) {
            progress = target;
            arrived();
            return;
        }
        // (the curve starts at three times its average speed)
        const toward = (target - progress) * speed > 0;
        const ms = toward ? 3 * left / Math.abs(speed) : (220 + 130 * left) * Theme.animationFactor;
        anim.duration = Math.round(Math.max(150, Math.min(450, ms)));
        anim.from = progress;
        anim.to = target;
        anim.start();
    }

    function arrived() {
        if (heading === 0 && progress <= 0) hide();
    }

    NumberAnimation {
        id: anim
        target: root
        property: "progress"
        easing.type: Easing.OutCubic
        onFinished: root.arrived()
    }

    // Meta+W: open it, or close it
    function toggle(list) {
        if (Session.locked) return;
        if (active && heading !== 0) {
            close();
            return;
        }
        if (!active) show(list);
        go(1, 0);
    }

    function close() {
        if (active) go(0, 0);
    }

    // Bring a window forward; the others go back to their places under it
    function pick(item) {
        if (!open) return;
        picked = item.address;
        if (item.toplevel && Tasks.windows.indexOf(item.toplevel) >= 0) Tasks.activate(item.toplevel);
        go(0, 0);
    }

    Connections {
        target: Session
        function onLockedChanged() {
            if (Session.locked) root.hide();
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "custom") {
                const data = event.data;
                if (!data.startsWith("kirkshell-overview,")) return;
                const parts = data.split(",");
                const what = parts[1];
                if (what === "move") root.move(Number(parts[2]), Number(parts[3]));
                else if (what === "up" || what === "down") root.begin(what, parts.slice(2).join(","));
                else if (what === "end") root.end(parts[2] === "cancel", Number(parts[3]));
                else if (what === "toggle") root.toggle(parts.slice(2).join(","));
            } else if (event.name === "workspacev2" && root.active && !root.tracking) {
                // another desktop came up: these aren't its windows
                root.close();
            }
        }
    }
}
