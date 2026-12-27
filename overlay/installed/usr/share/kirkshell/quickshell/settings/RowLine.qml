import QtQuick
import qs.common

// The line between two rows of a ListBox (hidden above the first one)
Rectangle {
    property bool first: false

    visible: !first
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.leftMargin: 10
    anchors.rightMargin: 10
    height: 1
    color: Theme.edge
}
