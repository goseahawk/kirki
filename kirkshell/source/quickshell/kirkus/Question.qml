import QtQuick
import QtQuick.Layouts
import qs.common

// A question over the window: what it's about, a way out, and the button that does it. Like the ones in
// Kirkshell Settings ("Keep these display settings?"). A page has its own: it puts itself over the whole window.
Rectangle {
    id: root

    // { title, text, yes, no (Cancel without it), run (what yes does) }
    property var asked: null

    function ask(question) {
        if (Window.contentItem && parent !== Window.contentItem) {
            parent = Window.contentItem;
            anchors.fill = parent;
        }
        asked = question;
        forceActiveFocus();
    }

    function answer(yes) {
        const q = asked;
        asked = null;
        if (yes && q && q.run) q.run();
    }

    z: 100
    visible: asked !== null
    color: Theme.alpha(Theme.window, 0.6)

    Keys.onEscapePressed: answer(false)
    Keys.onReturnPressed: answer(true)
    Keys.onEnterPressed: answer(true)

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onWheel: w => w.accepted = true
    }

    Frame {
        anchors.centerIn: parent
        width: Math.min(460, parent.width - 40)
        height: column.implicitHeight + 40

        ColumnLayout {
            id: column
            anchors.fill: parent
            anchors.margins: 20
            spacing: 12

            KText {
                Layout.fillWidth: true
                text: root.asked ? root.asked.title : ""
                font.pointSize: Theme.fontSize + 2
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
            }
            KText {
                Layout.fillWidth: true
                text: root.asked ? root.asked.text : ""
                color: Theme.textMuted
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 8

                Item { Layout.fillWidth: true }

                KButton {
                    text: root.asked && root.asked.no ? root.asked.no : "Cancel"
                    onClicked: root.answer(false)
                }
                KButton {
                    text: root.asked ? root.asked.yes : ""
                    primary: true
                    onClicked: root.answer(true)
                }
            }
        }
    }
}
