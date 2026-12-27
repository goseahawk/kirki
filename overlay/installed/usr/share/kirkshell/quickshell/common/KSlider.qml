import QtQuick

// A horizontal slider: a slim track filled with the accent color, and a
// round knob
Item {
    id: root

    property real value: 0
    property real from: 0
    property real to: 1
    property real step: 0.05
    // How far the wheel, or an arrow key, moves it if not by `step`
    readonly property real wheelStep: Math.max(step, (to - from) / 20)
    readonly property real keyStep: step > 0 ? step : wheelStep
    property bool muted: false
    // Whether the scroll wheel moves it. Not on a page that scrolls, like
    // Kirkshell Settings': the wheel scrolls the page there, also as it passes
    // over a slider (which moves when dragged, or clicked and then with the
    // arrow keys)
    property bool wheelMoves: true
    readonly property bool dragging: mouse.pressed

    // Emitted while the user moves the slider
    signal moved(real value)

    implicitWidth: 200
    implicitHeight: 24
    opacity: enabled ? 1 : 0.5
    activeFocusOnTab: true

    readonly property real fraction: Math.max(0, Math.min(1, (value - from) / (to - from)))

    function setFromX(x) {
        const f = Math.max(0, Math.min(1, (x - handle.width / 2) / (width - handle.width)));
        let v = from + f * (to - from);
        if (step > 0) v = Math.round(v / step) * step;
        root.moved(Math.max(from, Math.min(to, v)));
    }

    function nudge(d) {
        root.moved(Math.max(root.from, Math.min(root.to, root.value + d)));
    }

    Rectangle {
        id: groove
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 4
        radius: 2
        color: Theme.alpha(Theme.text, 0.16)

        Rectangle {
            width: handle.x + handle.width / 2
            height: parent.height
            radius: 2
            color: root.muted ? Theme.textMuted : Theme.accent
        }
    }

    Rectangle {
        id: handle
        readonly property bool big: mouse.containsMouse || mouse.pressed || root.activeFocus
        anchors.verticalCenter: parent.verticalCenter
        x: root.fraction * (root.width - width)
        width: big ? 18 : 16
        height: width
        radius: width / 2
        color: Theme.white
        border.width: root.activeFocus ? 2 : 1
        border.color: root.activeFocus ? Theme.accent : Theme.alpha(Theme.black, 0.18)
        Behavior on width { NumberAnimation { duration: Theme.shortAnim } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        onPressed: m => { root.forceActiveFocus(); root.setFromX(m.x); }
        onPositionChanged: m => { if (pressed) root.setFromX(m.x); }
        onWheel: w => {
            if (!root.wheelMoves) {
                w.accepted = false;         // (on to the page)
                return;
            }
            const steps = wheelSteps.take(w);
            if (steps !== 0) root.nudge(steps * root.wheelStep);
        }
    }

    WheelSteps { id: wheelSteps }

    Keys.onLeftPressed: nudge(-keyStep)
    Keys.onRightPressed: nudge(keyStep)
}
