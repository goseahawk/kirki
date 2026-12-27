import QtQuick
import QtQuick.Layouts
import qs.common

// A card holding a list (apps, devices, networks): put rows of the card's
// width in it, each with a line above it but the first (RowLine).
Rectangle {
    id: root

    default property alias rows: col.data
    readonly property real rowWidth: col.width

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + 12
    radius: Theme.cardRadius
    color: Theme.card
    border.width: 1
    border.color: Theme.edge

    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 6
    }
}
