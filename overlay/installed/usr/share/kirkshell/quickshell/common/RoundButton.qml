import QtQuick

// A round button with an icon (close, arrows, Lock, Power...)
Item {
    id: root

    property string icon: ""
    property string tooltip: ""
    property int size: 32
    property int iconSize: 16
    // How strongly it is filled when the mouse is not on it
    property real fill: 0.07
    property color tint: Theme.text
    readonly property bool hovered: mouse.containsMouse

    signal clicked

    implicitWidth: size
    implicitHeight: size
    opacity: enabled ? 1 : 0.4

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Theme.alpha(root.tint, root.fill + (mouse.pressed ? 0.11 : mouse.containsMouse ? 0.06 : 0))
        Behavior on color { ColorAnimation { duration: Theme.shortAnim } }
    }

    LineIcon {
        anchors.centerIn: parent
        name: root.icon
        size: root.iconSize
        color: root.tint
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }

    Tooltip {
        target: root
        show: root.tooltip !== "" && mouse.containsMouse
        text: root.tooltip
    }
}
