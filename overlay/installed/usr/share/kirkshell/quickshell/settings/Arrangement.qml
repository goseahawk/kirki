import QtQuick
import qs.common

// The screens that are on, drawn as boxes you can drag to arrange them.
Item {
    id: root

    // [{ key, label, detail, x, y, w, h }] in layout coordinates
    property var screens: []
    property string selected: ""

    signal picked(string key)
    // A box was dropped with its top left corner at x, y (layout coordinates)
    signal dropped(string key, real x, real y)

    readonly property int pad: 24
    // How the layout is drawn: its scale and offset. They stay put while a
    // box is being dragged.
    property real f: 0.1
    property real ox: 0
    property real oy: 0
    property real bx: 0
    property real by: 0
    property bool dragging: false

    function fit() {
        if (dragging || screens.length === 0 || width <= 0 || height <= 0) return;
        let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
        for (const s of screens) {
            x0 = Math.min(x0, s.x);
            y0 = Math.min(y0, s.y);
            x1 = Math.max(x1, s.x + s.w);
            y1 = Math.max(y1, s.y + s.h);
        }
        const w = Math.max(1, x1 - x0), h = Math.max(1, y1 - y0);
        // leave room to drag a screen to any side of the others
        const room = screens.length > 1 ? 1.4 : 1.15;
        f = Math.max(0.01, Math.min((width - 2 * pad) / (w * room), (height - 2 * pad) / (h * room)));
        bx = x0;
        by = y0;
        ox = Math.round((width - w * f) / 2);
        oy = Math.round((height - h * f) / 2);
    }

    onScreensChanged: fit()
    onWidthChanged: fit()
    onHeightChanged: fit()

    Repeater {
        model: root.screens

        Rectangle {
            id: box

            required property var modelData
            readonly property bool isSelected: root.selected === modelData.key

            x: root.ox + (modelData.x - root.bx) * root.f
            y: root.oy + (modelData.y - root.by) * root.f
            width: Math.max(12, modelData.w * root.f)
            height: Math.max(12, modelData.h * root.f)
            z: mouse.pressed ? 10 : isSelected ? 2 : 1
            radius: 4
            color: isSelected ? Theme.mix(Theme.view, Theme.accent, 0.22) : Theme.view
            border.width: isSelected ? 2 : 1
            border.color: isSelected ? Theme.accent : Theme.alpha(Theme.text, 0.35)

            Column {
                anchors.centerIn: parent
                width: parent.width - 12
                spacing: 2

                KText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: box.modelData.label
                    font.weight: Font.DemiBold
                }

                KText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: box.modelData.detail
                    color: Theme.textMuted
                    font.pointSize: Theme.smallFontSize
                }
            }

            MouseArea {
                id: mouse

                // where the box and the pointer were when it was picked up
                property point startBox
                property point startPointer

                anchors.fill: parent
                cursorShape: root.screens.length > 1 ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
                drag.target: root.screens.length > 1 ? box : null
                drag.threshold: 4
                onPressed: m => {
                    startBox = Qt.point(box.x, box.y);
                    startPointer = mapToItem(root, m.x, m.y);
                    root.picked(box.modelData.key);
                }
                onPositionChanged: if (drag.active) root.dragging = true
                onReleased: m => {
                    if (!root.dragging) return;
                    root.dragging = false;
                    // from where the pointer was let go
                    const p = mapToItem(root, m.x, m.y);
                    const x = startBox.x + p.x - startPointer.x;
                    const y = startBox.y + p.y - startPointer.y;
                    root.dropped(box.modelData.key, root.bx + (x - root.ox) / root.f, root.by + (y - root.oy) / root.f);
                }
                onCanceled: {
                    if (!root.dragging) return;
                    root.dragging = false;
                    root.dropped(box.modelData.key, box.modelData.x, box.modelData.y);
                }
            }
        }
    }
}
