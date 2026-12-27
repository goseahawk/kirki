import QtQuick
import qs.common

// The application launcher button: the Kirkus bird, with nothing round it
// until you point at it (as with the apps next to it) or open the launcher
Item {
    id: root

    required property var panel
    readonly property bool open: Ui.popup === "launcher" && Ui.popupScreen === panel.screen

    implicitWidth: panel.thickness
    implicitHeight: panel.thickness

    HoverRect {
        anchors.fill: parent
        anchors.topMargin: 5
        anchors.bottomMargin: 5
        anchors.leftMargin: 1
        anchors.rightMargin: 1
        radius: Theme.radius + 1
        hovered: mouse.containsMouse
        pressed: mouse.pressed
        checked: root.open
    }

    BirdIcon {
        anchors.centerIn: parent
        size: Math.round(root.panel.thickness * 0.6)
        scale: mouse.pressed ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: 80 } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: {
            Ui.toggle("launcher", root.panel.screen, root.panel.centerOf(root));
        }
    }

    Tooltip {
        target: root
        show: mouse.containsMouse && !root.open
        text: "Apps"
        subtext: "Search and start apps (Meta)"
    }
}
