import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import qs.common
import qs.services
import "layout.js" as Layout

// The window overview on one screen: the windows of its desktop move from
// where they are to rows where all of them can be seen, as far as the swipe
// has gone (see services/Overview.qml). Click a window to bring it forward;
// click elsewhere, press Escape or swipe down to go back.
PanelWindow {
    id: root

    required property var modelData

    screen: modelData
    visible: Overview.active
    // (what is behind is covered quickly, so the windows don't show twice
    // as they move away from where they are)
    color: Qt.rgba(0, 0, 0, cover)
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kirkshell-overview"
    WlrLayershell.keyboardFocus: Overview.open && here ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    readonly property real p: Overview.progress
    readonly property real cover: 1 - Math.pow(1 - Math.min(1, p / 0.15), 2)
    readonly property bool here: !!Hyprland.focusedMonitor && !!screen && Hyprland.focusedMonitor.name === screen.name
    readonly property real screenWidth: screen ? screen.width : 1920
    readonly property real screenHeight: screen ? screen.height : 1080

    // This screen's windows, where they are on it
    readonly property var wins: {
        const s = root.screen;
        if (!s) return [];
        return Overview.items.filter(i => i.monitor === s.name).map(i => ({
            address: i.address, toplevel: i.toplevel, x: i.x - s.x, y: i.y - s.y, w: i.w, h: i.h
        }));
    }
    // ... and where they go
    readonly property int pad: Math.round(Math.max(24, Math.min(screenWidth, screenHeight) * 0.05))
    readonly property var slots: Layout.arrange(wins,
        { x: pad, y: pad, w: screenWidth - 2 * pad, h: screenHeight - 2 * pad }, 24, 52, 0.88)

    // (the windows stay where they are until this has been drawn, which
    // takes longer the first time: see Overview.waiting)
    property bool counted: false
    onVisibleChanged: {
        if (visible && !counted) {
            counted = true;
            Overview.waiting++;
        } else if (!visible) {
            counted = false;
        }
    }

    FrameAnimation {
        running: root.counted
        onTriggered: {
            if (currentFrame >= 2 && root.counted) {
                root.counted = false;
                Overview.waiting--;
            }
        }
    }

    // The window under the pointer or chosen with the keys
    property int selected: -1
    onWinsChanged: selected = -1

    function center(i) {
        const s = slots[i];
        return { x: s.x + wins[i].w * s.scale / 2, y: s.y + wins[i].h * s.scale / 2 };
    }

    // The nearest window that way (arrow keys)
    function step(dx, dy) {
        if (wins.length === 0) return;
        if (selected < 0 || selected >= wins.length) {
            selected = wins.length - 1;
            return;
        }
        const c = center(selected);
        let best = -1;
        let score = Infinity;
        for (let i = 0; i < wins.length; i++) {
            const o = center(i);
            const along = (o.x - c.x) * dx + (o.y - c.y) * dy;
            if (i === selected || along <= 0) continue;
            const across = Math.abs((o.x - c.x) * dy) + Math.abs((o.y - c.y) * dx);
            if (along + 2 * across < score) {
                score = along + 2 * across;
                best = i;
            }
        }
        if (best >= 0) selected = best;
    }

    // The next window in reading order (Tab)
    function cycle(by) {
        const n = wins.length;
        if (n === 0) return;
        const order = wins.map((w, i) => i).sort((a, b) =>
            Math.round(center(a).y - center(b).y) || center(a).x - center(b).x);
        const at = order.indexOf(selected);
        selected = order[at < 0 ? (by > 0 ? 0 : n - 1) : (at + by + n) % n];
    }

    // The desktop picture, darker the further it has gone
    Rectangle {
        anchors.fill: parent
        color: Theme.view
        opacity: wallpaper.opacity
        visible: wallpaper.status !== Image.Ready && opacity > 0
    }

    // (asked for just as Wallpaper.qml does, so that the two share it)
    Image {
        id: wallpaper
        anchors.fill: parent
        source: {
            const f = root.screen ? Overview.wallpapers[root.screen.name] : "";
            return f ? "file://" + f : "";
        }
        sourceSize: root.screen && Overview.wallpaperSizes[root.screen.name] || Qt.size(0, 0)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        opacity: root.cover * (1 - (Theme.dark ? 0.4 : 0.2) * root.p)
        visible: opacity > 0
    }

    MouseArea {
        anchors.fill: parent
        enabled: Overview.open
        onClicked: Overview.close()
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            const k = event.key;
            if (k === Qt.Key_Escape) {
                Overview.close();
            } else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) {
                if (root.selected >= 0 && root.selected < root.wins.length) Overview.pick(root.wins[root.selected]);
                else Overview.close();
            } else if (k === Qt.Key_Left) {
                root.step(-1, 0);
            } else if (k === Qt.Key_Right) {
                root.step(1, 0);
            } else if (k === Qt.Key_Up) {
                root.step(0, -1);
            } else if (k === Qt.Key_Down) {
                root.step(0, 1);
            } else if (k === Qt.Key_Tab) {
                root.cycle(1);
            } else if (k === Qt.Key_Backtab) {
                root.cycle(-1);
            } else {
                return;
            }
            event.accepted = true;
        }
    }

    Rectangle {
        anchors.centerIn: parent
        visible: root.wins.length === 0 && Overview.ready
        opacity: root.p
        width: none.implicitWidth + 40
        height: none.implicitHeight + 20
        radius: height / 2
        color: Theme.alpha(Theme.surface, 0.92)

        KText {
            id: none
            anchors.centerIn: parent
            text: "No windows open"
            font.pointSize: Theme.fontSize * 1.25
        }
    }

    Repeater {
        model: root.wins

        Item {
            id: win

            required property var modelData
            required property int index

            readonly property var slot: root.slots[index] || { x: modelData.x, y: modelData.y, scale: 1 }
            // Where the window is drawn now: between where it is and its place
            readonly property real s: 1 + (slot.scale - 1) * root.p
            readonly property real wx: modelData.x + (slot.x - modelData.x) * root.p
            readonly property real wy: modelData.y + (slot.y - modelData.y) * root.p
            readonly property real ww: modelData.w * s
            readonly property real wh: modelData.h * s
            readonly property bool gone: Tasks.windows.indexOf(modelData.toplevel) < 0
            readonly property bool lit: Overview.open && root.selected === index && root.p > 0.5
            readonly property var entry: gone ? null : Tasks.entryOf(modelData.toplevel)
            readonly property string icon: entry && entry.icon ? entry.icon : gone ? "" : Tasks.appIdOf(modelData.toplevel)

            // (the window clicked goes back over the others)
            z: Overview.picked === modelData.address ? root.wins.length : index
            opacity: gone ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.shortAnim } }

            RectangularShadow {
                x: win.wx
                y: win.wy
                width: win.ww
                height: win.wh
                offset.y: 6
                blur: 28
                radius: 4
                color: Qt.rgba(0, 0, 0, 0.5)
                opacity: Math.max(0, (root.p - 0.25) / 0.75)
                visible: opacity > 0 && Overview.ready
            }

            Rectangle {
                x: win.wx - 5
                y: win.wy - 5
                width: win.ww + 10
                height: win.wh + 10
                radius: Theme.bigRadius
                color: Theme.accentSoft
                border.width: 2
                border.color: Theme.accent
                opacity: win.lit ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Theme.shortAnim } }
            }

            // The window's picture, at its own size, made smaller (with the
            // round corners windows have: see hypr/kirkshell/look.lua)
            ClippingRectangle {
                x: win.wx
                y: win.wy
                width: win.modelData.w
                height: win.modelData.h
                radius: 12
                color: "transparent"
                scale: win.s
                transformOrigin: Item.TopLeft
                visible: Overview.ready

                // (if no picture came)
                Rectangle {
                    anchors.fill: parent
                    visible: !view.hasContent
                    color: Theme.window

                    KIcon {
                        anchors.centerIn: parent
                        name: win.icon
                        fallback: "application-x-executable"
                        implicitSize: Math.min(128, parent.width / 3, parent.height / 3)
                    }
                }

                ScreencopyView {
                    id: view

                    property bool counted: false

                    anchors.fill: parent
                    captureSource: Overview.active && !win.gone && win.modelData.toplevel ? win.modelData.toplevel.wayland : null
                    // (one picture while the windows move, then what they show)
                    live: !hasContent || Overview.settled

                    Component.onCompleted: {
                        if (captureSource && !hasContent) {
                            counted = true;
                            Overview.waiting++;
                        }
                    }
                    onHasContentChanged: {
                        if (hasContent && counted) {
                            counted = false;
                            Overview.waiting--;
                        }
                    }
                    Component.onDestruction: {
                        if (counted) Overview.waiting--;
                    }
                }
            }

            KIcon {
                x: win.wx + (win.ww - width) / 2
                y: win.wy + win.wh - height / 2
                implicitSize: 40
                name: win.icon
                fallback: "application-x-executable"
                opacity: Math.max(0, (root.p - 0.6) / 0.4)
                visible: opacity > 0 && Overview.ready
            }

            Rectangle {
                id: pill

                readonly property real most: Math.max(180, win.ww)

                x: win.wx + (win.ww - width) / 2
                y: win.wy + win.wh + 24
                width: Math.min(title.implicitWidth + 24, most)
                height: title.implicitHeight + 10
                radius: height / 2
                color: Theme.alpha(Theme.surface, 0.92)
                opacity: win.lit ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Theme.shortAnim } }

                KText {
                    id: title
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, pill.most - 24)
                    horizontalAlignment: Text.AlignHCenter
                    text: win.gone ? "" : Tasks.titleOf(win.modelData.toplevel)
                }
            }

            MouseArea {
                x: win.wx
                y: win.wy
                width: win.ww
                height: win.wh
                enabled: Overview.open && !win.gone
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                onContainsMouseChanged: {
                    if (containsMouse) root.selected = win.index;
                    else if (root.selected === win.index) root.selected = -1;
                }
                // (the middle button closes the window)
                onClicked: mouse => {
                    if (mouse.button === Qt.MiddleButton) Tasks.close(win.modelData.toplevel);
                    else Overview.pick(win.modelData);
                }
            }
        }
    }
}
