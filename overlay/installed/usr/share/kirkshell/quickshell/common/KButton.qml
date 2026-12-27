import QtQuick

// A push button: a soft filled shape, in the accent color for the main one.
// Switched off, its words turn gray (not faded, they can still be read).
Item {
    id: root

    property string text: ""
    property string icon: ""
    property bool primary: false
    readonly property bool hovered: mouse.containsMouse
    readonly property color ink: !enabled ? Theme.textMuted : primary ? Theme.accentText : Theme.text

    signal clicked

    implicitWidth: Math.max(80, row.implicitWidth + 28)
    implicitHeight: Math.max(34, row.implicitHeight + 14)
    activeFocusOnTab: true

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: !root.enabled ? Theme.controlOff
             : root.primary ? (mouse.pressed ? Theme.accentFillPressed : root.hovered ? Theme.accentFillHover : Theme.accentFill)
             : (mouse.pressed ? Theme.controlPressed : root.hovered ? Theme.controlHover : Theme.control)
        border.width: root.activeFocus ? 2 : 0
        border.color: root.primary ? Theme.text : Theme.accent

        Behavior on color { ColorAnimation { duration: Theme.shortAnim } }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 7

        LineIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            size: 16
            color: root.ink
            visible: root.icon !== ""
        }

        KText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: root.ink
            font.weight: Font.Medium
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }

    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    Keys.onSpacePressed: clicked()
}
