import QtQuick

// A flat button with an icon (and an optional label under or next to it)
Item {
    id: root

    property string icon: ""
    // It is an app's, not one of the shell's line icons
    property bool appIcon: false
    property string text: ""
    // A line icon after the words
    property string endIcon: ""
    property string tooltip: ""
    property int iconSize: 22
    property bool checked: false
    property bool flat: true
    property bool labelBeside: true
    readonly property bool hovered: mouse.containsMouse
    readonly property bool pressed: mouse.pressed

    signal clicked(var mouse)
    signal pressAndHold

    implicitWidth: row.implicitWidth + 12
    implicitHeight: Math.max(iconSize, label.implicitHeight) + 12

    HoverRect {
        anchors.fill: parent
        hovered: root.hovered
        pressed: root.pressed
        checked: root.checked
        idleColor: root.flat ? "transparent" : Theme.alpha(Theme.text, 0.07)
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        EntryIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            appIcon: root.appIcon
            fallback: "application-x-executable"
            size: root.iconSize
            visible: root.icon !== "" || root.appIcon
        }

        KText {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            visible: root.text !== ""
        }

        LineIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: root.endIcon
            size: 14
            visible: root.endIcon !== ""
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: m => root.clicked(m)
        onPressAndHold: root.pressAndHold()
    }

    Tooltip {
        target: root
        show: root.tooltip !== "" && root.hovered && !root.pressed
        text: root.tooltip
    }
}
