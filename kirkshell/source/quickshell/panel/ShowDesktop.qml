import QtQuick
import qs.common

// Show the desktop: hides all windows; click again to bring them back
// (Kirkshell Settings > Desktop puts this button on the panel)
Item {
    id: root

    required property var panel

    implicitWidth: panel.iconSize + 14
    implicitHeight: panel.thickness

    HoverRect {
        anchors.fill: parent
        anchors.topMargin: 3
        anchors.bottomMargin: 3
        hovered: mouse.containsMouse
        pressed: mouse.pressed
    }

    LineIcon {
        anchors.centerIn: parent
        name: "panel-bottom-close"
        size: root.panel.lineIconSize
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: Ui.hypr("kirkshell.show_desktop()")
    }

    Tooltip {
        target: root
        show: mouse.containsMouse
        text: "Show Desktop"
        subtext: "Click again to bring the windows back"
    }
}
