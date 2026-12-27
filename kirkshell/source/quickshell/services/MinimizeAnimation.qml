pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common

// The minimize animation: a window going into its icon on the panel, and
// coming back out of it. Kirkshell's Hyprland config says when a window is
// about to go or come back (an event, see hypr/kirkshell/session.lua) and
// waits; effects/GenieAnimation.qml draws it from a picture of the window and
// tells Hyprland when the window itself can go or come back.
Singleton {
    id: root

    // Animations under way: { id, kind ("minimize" or "restore"), token,
    // address ("0x..."), screen, box and target (rects on that screen: the
    // window and its icon), radius (its corners), picture (for restore) }.
    property var running: []
    property int lastId: 0

    // Pictures of minimized windows, for the way back: address -> ItemGrabResult
    readonly property var pictures: ({})

    // The apps on the panels (panel/TaskButton.qml), for where the icons are
    readonly property var buttons: []

    function addButton(button) {
        if (buttons.indexOf(button) < 0) buttons.push(button);
    }
    function removeButton(button) {
        const i = buttons.indexOf(button);
        if (i >= 0) buttons.splice(i, 1);
    }

    function screenNamed(name) {
        const list = Quickshell.screens;
        for (let i = 0; i < list.length; i++)
            if (list[i].name === name) return list[i];
        return list.length > 0 ? list[0] : null;
    }

    // Where the window's icon is on the panel of that screen
    function targetFor(address, screen) {
        const bare = address.replace(/^0x/, "");
        const mine = buttons.filter(b => b.panel && b.panel.screen === screen);
        let button = mine.find(b => b.windows.some(t => t.address === bare));
        if (!button) {
            const t = Hyprland.toplevels.values.find(t => t.address === bare);
            const key = t ? Tasks.keyOf(t) : "";
            button = mine.find(b => key !== "" && b.group.key === key);
        }
        if (button) return button.iconRect();
        // no icon for it: the middle of the panel
        return Qt.rect(screen.width / 2 - 14, screen.height - 36, 28, 28);
    }

    function tellHyprland(anim, animated) {
        const what = anim.kind === "minimize" ? "minimize_now" : "restore_now";
        Ui.hypr(`kirkshell.${what}("${anim.address}", ${anim.token}, ${animated ? "true" : "false"})`);
    }

    // "kirkshell-minimize,TOKEN,ADDRESS,X,Y,WIDTH,HEIGHT,MONITOR,RADIUS"
    // (and the same for restore): from Hyprland, with the window as seen
    // (title bar and border included) in Hyprland's coordinates
    function request(data) {
        const parts = data.split(",");
        if (parts.length < 9) return;
        const kind = parts[0].replace(/^kirkshell-/, "");
        const anim = {
            kind: kind,
            token: parseInt(parts[1]),
            address: parts[2],
            radius: parseFloat(parts[8]) || 0
        };
        const screen = screenNamed(parts[7]);
        let animate = Settings.animateMinimize && !Session.locked && screen !== null;
        if (animate) {
            // on that screen, and only the part of the window on it
            const x = parseInt(parts[3]) - screen.x, y = parseInt(parts[4]) - screen.y;
            const x1 = Math.max(0, x), y1 = Math.max(0, y);
            const x2 = Math.min(screen.width, x + parseInt(parts[5])), y2 = Math.min(screen.height, y + parseInt(parts[6]));
            anim.screen = screen;
            anim.box = Qt.rect(x1, y1, x2 - x1, y2 - y1);
            anim.target = targetFor(anim.address, screen);
            animate = x2 - x1 >= 8 && y2 - y1 >= 8;
        }
        if (kind === "restore") {
            anim.picture = pictures[anim.address] || null;
            if (!anim.picture) animate = false;
        }
        if (!animate) {
            tellHyprland(anim, false);
            return;
        }
        anim.id = ++lastId;
        running = running.concat([anim]);
    }

    // An animation is over; a minimize leaves its picture for the way back
    function finish(anim, picture) {
        running = running.filter(a => a.id !== anim.id);
        if (anim.kind === "minimize" && picture) pictures[anim.address] = picture;
        else if (anim.kind === "restore") delete pictures[anim.address];
    }

    // Moves of windows, for the animations waiting for one (address without 0x)
    signal windowMoved(string address, string workspace)
    signal windowClosed(string address)

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const n = event.name;
            if (n === "custom") {
                if (event.data.startsWith("kirkshell-minimize,") || event.data.startsWith("kirkshell-restore,"))
                    root.request(event.data);
            } else if (n === "movewindowv2") {
                // "ADDRESS,WORKSPACE_ID,WORKSPACE_NAME"
                const parts = event.data.split(",");
                const workspace = parts.slice(2).join(",");
                root.windowMoved(parts[0], workspace);
                // brought back some other way: its picture is old
                if (!workspace.startsWith("special:") && !root.running.some(a => a.address === "0x" + parts[0]))
                    delete root.pictures["0x" + parts[0]];
            } else if (n === "closewindow") {
                delete root.pictures["0x" + event.data];
                root.windowClosed(event.data);
            }
        }
    }
}
