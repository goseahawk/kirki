import QtQuick

// Rounded background for things you can hover and click: a soft shade on
// hover and press, and a soft accent pill when selected
Rectangle {
    id: root

    property bool hovered: false
    property bool pressed: false
    property bool checked: false
    property color idleColor: "transparent"

    radius: Theme.radius
    color: checked ? (hovered ? Theme.alpha(Theme.accent, 0.28) : Theme.accentSoft)
         : pressed ? Theme.pressed : hovered ? Theme.hover : idleColor

    Behavior on color {
        ColorAnimation { duration: Theme.shortAnim }
    }
}
