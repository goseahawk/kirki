import QtQuick

// Tells a mouse pointer that moves from one that only rests where a list
// opens, or changes, under it. Qt says that it "entered" a row for both, and
// a pointer nobody touches shouldn't take the selection from the keyboard.
// Put one in the item that the list is in, and call moves() from the rows.
HoverHandler {
    id: root

    property var last: null

    onPointChanged: {
        if (hovered) last = Qt.point(point.scenePosition.x, point.scenePosition.y);
    }

    // Whether the pointer moved onto (or in) this MouseArea
    function moves(area) {
        const p = area.mapToItem(null, area.mouseX, area.mouseY);
        const was = last;
        last = p;
        return was !== null && (Math.abs(p.x - was.x) >= 1 || Math.abs(p.y - was.y) >= 1);
    }

    function forget() {
        last = null;
    }
}
