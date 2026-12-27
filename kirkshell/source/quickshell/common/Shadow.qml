import QtQuick

// A soft drop shadow, drawn as rings of rounded rectangles round the item it
// belongs to (works everywhere, no GPU effects needed). Only the outside is
// shaded, so see-through pop-ups stay clear. Put it behind the item.
Item {
    id: root

    property real radius: Theme.bigRadius
    property real strength: Theme.dark ? 0.36 : 0.16
    property int spread: 14

    Repeater {
        model: 6
        Rectangle {
            required property int index
            readonly property real grow: (index + 1) * root.spread / 6
            x: -grow
            y: -grow
            width: root.width + grow * 2
            height: root.height + grow * 2
            radius: root.radius + grow
            color: "transparent"
            border.width: grow
            border.color: "black"
            opacity: root.strength / 4 * (1 - index / 7)
        }
    }
}
