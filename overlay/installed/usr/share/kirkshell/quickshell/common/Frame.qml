import QtQuick

// Background of pop-ups, menus and dialogs: rounded, with a thin outline
// and a soft shadow. Pop-ups pass Theme.glassSurface, which is see-through
// (with Hyprland's blur behind it) unless Reduce transparency is on.
Item {
    id: root

    property real radius: Theme.bigRadius
    property color color: Theme.surface
    property bool shadow: true

    Shadow {
        anchors.fill: parent
        radius: root.radius
        visible: root.shadow
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: root.color
        border.width: 1
        border.color: Theme.edge
    }
}
