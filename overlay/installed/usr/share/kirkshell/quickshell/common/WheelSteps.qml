import QtQuick

// The steps a scroll wheel has turned. A touchpad sends many small movements
// instead, which are added up until they make one, so that both change
// things as fast.
QtObject {
    // How far fingers on a touchpad go for one step, in the wheel's units
    // (120 is one step of a wheel, or 10 pixels)
    property int fingers: 240
    // Scrolling sideways counts too (to the right is on, like down)
    property bool sideways: false

    property real rest: 0

    // How many steps up (or, below zero, down) this movement makes
    function take(wheel) {
        // (a touchpad tells when the fingers go down and up again, without
        // having moved; a wheel doesn't)
        const touchpad = wheel.phase !== Qt.NoScrollPhase;
        if (wheel.phase === Qt.ScrollBegin) rest = 0;
        const a = wheel.angleDelta;
        const d = Math.abs(a.x) <= Math.abs(a.y) ? a.y : sideways ? a.x : 0;
        if (d === 0) return 0;
        if (d * rest < 0) rest = 0;
        rest += d / (touchpad ? fingers : 120);
        const steps = Math.trunc(rest);
        rest -= steps;
        return steps;
    }
}
