import QtQuick
import Quickshell

// A small tooltip shown above an item after hovering it for a moment
PopupWindow {
    id: root

    property Item target: null
    property string text: ""
    property string subtext: ""
    property bool show: false

    anchor.item: target
    anchor.edges: Edges.Top
    anchor.gravity: Edges.Top
    visible: show && text !== "" && delay.done
    color: "transparent"
    implicitWidth: Math.min(420, Math.max(title.implicitWidth, sub.implicitWidth) + 24)
    implicitHeight: col.implicitHeight + 14

    onShowChanged: {
        if (show) delay.restart();
        else { delay.stop(); delay.done = false; }
    }

    Timer {
        id: delay
        property bool done: false
        interval: 600
        onTriggered: done = true
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: Theme.tooltip
        border.width: 1
        border.color: Theme.edge

        Column {
            id: col
            anchors.centerIn: parent
            spacing: 2

            KText {
                id: title
                text: root.text
                color: Theme.tooltipText
                font.weight: root.subtext !== "" ? Font.DemiBold : Font.Normal
                width: Math.min(implicitWidth, 400)
            }

            KText {
                id: sub
                text: root.subtext
                color: Theme.alpha(Theme.tooltipText, 0.75)
                font.pointSize: Theme.smallFontSize
                visible: text !== ""
                width: Math.min(implicitWidth, 400)
                wrapMode: Text.Wrap
                maximumLineCount: 4
            }
        }
    }
}
