import QtQuick
import Quickshell
import qs.common
import qs.services

// The apps on the panel: pinned apps and open windows, grouped by app.
// Drag them along the panel to put them in another order; drop an app from
// the launcher (or its desktop file from a file manager) to pin it there.
Item {
    id: root

    required property var panel
    // Where this item starts on the panel (to put the apps in the middle of
    // the panel with "Apps in the middle", Kirkshell Settings > Desktop)
    property real leftEdge: 0

    // The task button whose previews are showing (or about to)
    property var previewButton: null
    property var hoveredButton: null
    property bool previewHovered: false

    // An app being moved along the panel, and its place among the apps once
    // moved: its button dragged with the pointer ("byPointer": it follows
    // the pointer moveDx from its place), or the app dragged in from the
    // launcher when it is on the panel already
    property string moveKey: ""
    property int moveTo: -1
    property real moveDx: 0
    property bool byPointer: false
    readonly property int moveFrom: moveKey === "" ? -1 : Tasks.groups.findIndex(g => g.key === moveKey)
    // An app dragged in that is not on the panel yet: the place it would get
    property int gapAt: -1
    property var dropEntry: null
    // The other buttons slide aside to make room (but jump when it lands)
    property bool slide: true

    readonly property int buttonWidth: Math.round(panel.thickness * 1.15)
    readonly property real slot: buttonWidth + row.spacing

    implicitHeight: panel.thickness

    function showMenu(button, group) {
        hidePreview();
        Ui.toggle("task-menu", panel.screen, panel.centerOf(button), group);
    }

    // Window previews open after hovering a moment, and stay open while
    // the pointer moves between tasks or into the previews
    function hoverStart(button) {
        hoveredButton = button;
        closeTimer.stop();
        if (Ui.popup === "task-menu" || moveKey !== "") return;
        if (previewButton !== null) previewButton = button;
        else openTimer.restart();
    }

    function hoverEnd(button) {
        if (hoveredButton === button) hoveredButton = null;
        openTimer.stop();
        closeTimer.restart();
    }

    function hidePreview() {
        openTimer.stop();
        closeTimer.stop();
        previewButton = null;
    }

    onPreviewHoveredChanged: {
        if (previewHovered) closeTimer.stop();
        else closeTimer.restart();
    }

    Timer {
        id: openTimer
        interval: 500
        onTriggered: if (root.hoveredButton) root.previewButton = root.hoveredButton
    }

    Timer {
        id: closeTimer
        interval: 350
        onTriggered: if (!root.hoveredButton && !root.previewHovered) root.previewButton = null
    }

    // How far the button at a place moves aside for the app being moved
    function offsetOf(index) {
        if (moveFrom >= 0) {
            if (index === moveFrom) return byPointer ? 0 : (moveTo - moveFrom) * slot;
            if (moveFrom < moveTo && index > moveFrom && index <= moveTo) return -slot;
            if (moveTo < moveFrom && index >= moveTo && index < moveFrom) return slot;
            return 0;
        }
        return gapAt >= 0 && index >= gapAt ? slot : 0;
    }

    // Back to no app being moved, with everything where it is
    function finish() {
        slide = false;
        moveKey = "";
        moveTo = -1;
        moveDx = 0;
        byPointer = false;
        gapAt = -1;
        dropEntry = null;
        slide = true;
    }

    // Dragging a button along the panel
    function dragStart(button) {
        if (moveKey !== "" || dropEntry !== null) return false;
        hidePreview();
        if (Ui.popup === "task-menu") Ui.close();
        byPointer = true;
        moveDx = 0;
        moveKey = button.group.key;
        if (moveFrom < 0) {
            finish();
            return false;
        }
        moveTo = moveFrom;
        return true;
    }

    function dragMove(dx) {
        if (!byPointer || moveFrom < 0) return;
        // (not much past either end of the row)
        const first = -moveFrom * slot - slot / 3;
        const last = (Tasks.groups.length - 1 - moveFrom) * slot + slot / 3;
        moveDx = Math.max(first, Math.min(last, dx));
        moveTo = Tasks.allowedPlace(moveKey, moveFrom + Math.round(moveDx / slot), false);
    }

    function dragEnd(button, drop) {
        const key = moveKey;
        const from = moveFrom;
        const to = moveTo;
        const dx = moveDx;
        finish();
        if (from < 0) return;
        if (drop && to >= 0 && to !== from) Tasks.place(key, to, null, false);
        // it glides from where it was let go into its place
        const now = Tasks.groups.findIndex(g => g.key === key);
        if (now >= 0) button.glideFrom((from - now) * slot + dx);
    }

    // An app dragged in from the launcher, or a desktop file from a file
    // manager
    function entryOfDrag(drag) {
        if (Ui.draggedApp) return Ui.draggedApp;
        if (!drag.hasUrls) return null;
        for (const url of drag.urls) {
            const e = Apps.entryOfFile(url);
            if (e) return e;
        }
        return null;
    }

    function dropOver(x) {
        const list = Tasks.groups;
        const key = dropEntry.id;
        const gap = Math.max(0, Math.min(list.length, Math.round((x - row.x) / slot)));
        const from = list.findIndex(g => g.key === key);
        if (from >= 0) {
            gapAt = -1;
            moveKey = key;
            moveTo = Tasks.allowedPlace(key, gap > from ? gap - 1 : gap, true);
        } else {
            moveKey = "";
            gapAt = Tasks.allowedPlace(key, gap, true);
        }
    }

    function dropApp() {
        const entry = dropEntry;
        const to = moveKey !== "" ? moveTo : gapAt;
        finish();
        if (entry && to >= 0) Tasks.place(entry.id, to, entry, true);
    }

    DropArea {
        anchors.fill: parent

        onEntered: drag => {
            const e = root.byPointer ? null : root.entryOfDrag(drag);
            if (!e) {
                drag.accepted = false;
                return;
            }
            root.hidePreview();
            root.dropEntry = e;
            drag.accept(Qt.CopyAction);
            root.dropOver(drag.x);
        }
        onPositionChanged: drag => {
            if (root.dropEntry) root.dropOver(drag.x);
        }
        onExited: if (root.dropEntry) root.finish()
        onDropped: drop => {
            if (!root.dropEntry) return;
            drop.accept(Qt.CopyAction);
            root.dropApp();
        }
    }

    Row {
        id: row
        height: parent.height
        spacing: 2
        x: Settings.centerApps ? Math.max(0, Math.min(root.width - width, Math.round((root.panel.width - width) / 2 - root.leftEdge))) : 0
        Behavior on x {
            enabled: root.moveKey === "" && root.dropEntry === null
            NumberAnimation { duration: Theme.popAnim; easing.type: Easing.OutCubic }
        }

        Repeater {
            // Keyed by app, so buttons stay put while windows come and go
            model: ScriptModel {
                values: Tasks.groups
                objectProp: "key"
            }

            TaskButton {
                required property var modelData
                required property int index
                group: modelData
                position: index
                panel: root.panel
                manager: root
                height: row.height
            }
        }
    }

    TaskPreview {
        manager: root
        button: root.previewButton
    }
}
