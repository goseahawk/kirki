import QtQuick

// A context menu drawn inside a pop-up: call open(entries, x, y).
// Covers its parent so a click outside closes it.
Item {
    id: root

    property bool shown: false
    property var entries: []

    anchors.fill: parent
    visible: shown
    z: 1000

    function open(list, x, y) {
        entries = list;
        list_.current = -1;
        shown = true;
        // Keep it inside the pop-up
        const w = list_.implicitWidth;
        const h = list_.implicitHeight;
        frame.x = Math.max(4, Math.min(root.width - w - 4, x));
        frame.y = Math.max(4, Math.min(root.height - h - 4, y));
        list_.forceActiveFocus();
    }

    function close() {
        shown = false;
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: root.close()
        onWheel: w => w.accepted = true
    }

    Frame {
        id: frame
        width: list_.implicitWidth
        height: list_.implicitHeight
        radius: Theme.cardRadius
        color: Theme.card

        MenuList {
            id: list_
            anchors.fill: parent
            entries: root.entries
            onTriggered: root.close()
            Keys.onEscapePressed: root.close()
        }
    }
}
