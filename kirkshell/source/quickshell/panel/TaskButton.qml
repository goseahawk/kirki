import QtQuick
import Quickshell
import qs.common
import qs.services

// One app on the panel, with its windows
Item {
    id: root

    required property var group
    required property var panel
    required property var manager
    property int position: 0

    readonly property var windows: group.windows
    readonly property bool running: windows.length > 0
    readonly property bool active: windows.some(t => Tasks.isActive(t))
    readonly property bool urgent: windows.some(t => t.urgent)
    readonly property bool allMinimized: running && windows.every(t => Tasks.isMinimized(t))
    readonly property bool hovered: mouse.containsMouse

    // Being dragged along the panel (it follows the pointer)
    readonly property bool dragged: manager.byPointer && manager.moveKey === group.key
    // Moving aside to make room for an app being dragged
    property real shift: manager.offsetOf(position)
    Behavior on shift {
        enabled: root.manager.slide
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }
    // Once dropped: gliding from where it was let go into its place
    property real glide: 0
    function glideFrom(dx) {
        glide = dx;
        if (dx !== 0) gliding.restart();
    }
    NumberAnimation {
        id: gliding
        target: root
        property: "glide"
        to: 0
        duration: 150
        easing.type: Easing.OutCubic
    }

    width: manager.buttonWidth
    height: panel.thickness
    z: dragged ? 2 : 0
    transform: Translate {
        x: root.dragged ? root.manager.moveDx : root.shift + root.glide
    }

    // Where the icon is on the screen (minimized windows go into it)
    function iconRect() {
        return panel.rectOf(icon);
    }
    Component.onCompleted: MinimizeAnimation.addButton(root)
    Component.onDestruction: MinimizeAnimation.removeButton(root)

    onHoveredChanged: {
        if (hovered) manager.hoverStart(root);
        else manager.hoverEnd(root);
    }

    // Background: a lit tile for the app you are using; a soft one when
    // hovered, or when the app asks for attention
    Rectangle {
        id: background
        anchors.fill: parent
        anchors.topMargin: 5
        anchors.bottomMargin: 5
        anchors.leftMargin: 1
        anchors.rightMargin: 1
        radius: Theme.radius + 1
        color: root.urgent ? Theme.alpha(Theme.neutral, 0.35)
             : mouse.pressed ? Theme.alpha(Theme.text, 0.18)
             : root.active ? Theme.alpha(Theme.text, root.hovered ? 0.16 : 0.11)
             : root.hovered ? Theme.alpha(Theme.text, 0.08) : "transparent"

        Behavior on color { ColorAnimation { duration: Theme.shortAnim } }

        // Pulse a few times when an app asks for attention
        SequentialAnimation on opacity {
            running: root.urgent && !root.active
            loops: 6
            NumberAnimation { from: 1; to: 0.5; duration: 500 }
            NumberAnimation { from: 0.5; to: 1; duration: 500 }
            onRunningChanged: if (!running) background.opacity = 1
        }
    }

    KIcon {
        id: icon
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -1
        name: Tasks.iconOf(root.group)
        fallback: "application-x-executable"
        implicitSize: Math.round(root.panel.thickness * 0.56)
        opacity: root.allMinimized ? 0.6 : 1
        scale: root.dragged ? 1.1 : mouse.pressed ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: 80 } }
    }

    // Under the icon: an accent line for the app you are using, a dot for
    // each of the other apps' windows (up to three)
    Rectangle {
        visible: root.active
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 2
        width: 16
        height: 3
        radius: 1.5
        color: Theme.accent
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 2
        spacing: 3
        visible: root.running && !root.active

        Repeater {
            model: Math.min(3, root.windows.length)

            Rectangle {
                width: 4
                height: 4
                radius: 2
                color: Theme.alpha(Theme.text, root.allMinimized ? 0.35 : 0.65)
            }
        }
    }

    MouseArea {
        id: mouse

        // Where the left button went down (in the app row), and whether the
        // button has been dragged since
        property real pressX: 0
        property bool moved: false

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

        function rowX(m) {
            return mapToItem(root.manager, m.x, 0).x;
        }

        onPressed: m => {
            moved = false;
            if (m.button === Qt.LeftButton) pressX = rowX(m);
        }
        onPositionChanged: m => {
            if (!(pressedButtons & Qt.LeftButton)) return;
            const dx = rowX(m) - pressX;
            if (!moved) {
                if (Math.abs(dx) < Qt.styleHints.startDragDistance) return;
                moved = root.manager.dragStart(root);
                if (!moved) return;
            }
            root.manager.dragMove(dx);
        }
        onReleased: m => {
            if (moved && root.dragged) root.manager.dragEnd(root, true);
        }
        onCanceled: {
            if (moved && root.dragged) root.manager.dragEnd(root, false);
        }
        onClicked: m => {
            if (moved) return;
            root.manager.hidePreview();
            if (m.button === Qt.LeftButton) {
                Tasks.activateGroup(root.group);
            } else if (m.button === Qt.MiddleButton) {
                if (root.group.entry) Apps.launch(root.group.entry);
            } else {
                root.manager.showMenu(root, root.group);
            }
        }
    }
}
