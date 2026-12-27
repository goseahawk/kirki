import QtQuick
import qs.common

// kirki's updates in Quick Settings, while there's something to say: a new version that's ready, one installing
// (with how far it is) or a restart to finish one. It opens Updates in Kirkshell Settings. (Like Quick Settings' own
// rows, with a second line.)
Item {
    id: row

    visible: Kirkus.update !== ""
    implicitHeight: words.implicitHeight + 16

    // (Quick Settings is made as it opens: a good moment to look whether an update still runs)
    Component.onCompleted: Kirkus.recheck()

    HoverRect {
        anchors.fill: parent
        hovered: mouse.containsMouse
        pressed: mouse.pressed
    }

    UpdateIcon {
        id: icon
        x: 7
        anchors.verticalCenter: parent.verticalCenter
        size: 18
    }

    Column {
        id: words
        anchors.left: icon.right
        anchors.leftMargin: 15
        anchors.right: arrow.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        KText {
            width: parent.width
            text: Kirkus.text
        }
        KText {
            width: parent.width
            visible: text !== ""
            text: Kirkus.update === "running" ? Kirkus.step : ""
            color: Theme.textMuted
            font.pointSize: Theme.smallFontSize
        }
        // how far it is
        Rectangle {
            visible: Kirkus.update === "running"
            width: parent.width
            height: 4
            radius: 2
            color: Theme.alpha(Theme.text, 0.12)

            Rectangle {
                visible: Kirkus.progress >= 0
                width: Math.max(4, parent.width * Kirkus.progress)
                height: parent.height
                radius: 2
                color: Theme.accent
            }
        }
    }

    LineIcon {
        id: arrow
        anchors.right: parent.right
        anchors.rightMargin: 9
        anchors.verticalCenter: parent.verticalCenter
        name: "chevron-right"
        size: 16
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: {
            Ui.close();
            Ui.openSettings(Kirkus.page);
        }
    }
}
