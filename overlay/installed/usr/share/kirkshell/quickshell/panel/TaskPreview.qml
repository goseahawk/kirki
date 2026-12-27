import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.common
import qs.services

// Shown with the mouse on an app on the panel: a live picture of each of
// its windows (click one to switch to it), or what the app is
PopupWindow {
    id: root

    required property var manager
    property var button: null

    // Re-open at the new task so the pop-up moves with the pointer
    property var shownButton: null
    onButtonChanged: {
        if (button === null) {
            shownButton = null;
        } else if (shownButton !== null && shownButton !== button) {
            shownButton = null;
            reopen.restart();
        } else {
            shownButton = button;
        }
    }

    Timer {
        id: reopen
        interval: 1
        onTriggered: root.shownButton = root.button
    }

    readonly property var group: shownButton ? shownButton.group : null
    readonly property var windows: group ? group.windows : []
    readonly property bool listMode: windows.length > 5

    visible: shownButton !== null
    color: "transparent"
    anchor.item: shownButton
    anchor.edges: Edges.Top
    anchor.gravity: Edges.Top

    implicitWidth: card.implicitWidth + 32
    implicitHeight: card.implicitHeight + 32

    HoverHandler {
        onHoveredChanged: root.manager.previewHovered = hovered
    }

    Frame {
        anchors.fill: card
        color: Theme.glassSurface
    }

    ColumnLayout {
        id: card
        // (room for the shadow)
        x: 16
        y: 16
        spacing: 6

        // Pinned app that is not running: its name and what it is
        ColumnLayout {
            visible: root.windows.length === 0 && root.group !== null
            Layout.margins: 10
            spacing: 2

            KText {
                text: root.group ? Tasks.nameOf(root.group) : ""
                font.weight: Font.DemiBold
                Layout.maximumWidth: 320
            }
            KText {
                text: root.group && root.group.entry ? (root.group.entry.genericName || root.group.entry.comment || "") : ""
                color: Theme.textMuted
                visible: text !== ""
                Layout.maximumWidth: 320
            }
        }

        // Thumbnails
        Row {
            visible: root.windows.length > 0 && !root.listMode
            Layout.margins: 6
            spacing: 6

            Repeater {
                model: ScriptModel { values: root.listMode ? [] : root.windows }

                Item {
                    id: thumb

                    required property var modelData
                    readonly property bool hovered: thumbMouse.containsMouse || closeMouse.containsMouse

                    width: 220
                    height: 162

                    HoverRect {
                        anchors.fill: parent
                        hovered: thumb.hovered
                        checked: Tasks.isActive(thumb.modelData)
                    }

                    RowLayout {
                        id: header
                        x: 8
                        y: 6
                        width: parent.width - 16
                        height: 24
                        spacing: 6

                        KIcon {
                            name: root.group ? Tasks.iconOf(root.group) : ""
                            fallback: "application-x-executable"
                            implicitSize: 16
                        }
                        KText {
                            text: Tasks.titleOf(thumb.modelData)
                            Layout.fillWidth: true
                        }
                        Item {
                            implicitWidth: 20
                            implicitHeight: 20

                            Rectangle {
                                anchors.fill: parent
                                radius: 10
                                visible: closeMouse.containsMouse
                                color: Theme.alpha(Theme.negative, 0.85)
                            }
                            LineIcon {
                                anchors.centerIn: parent
                                name: "x"
                                size: 16
                                color: closeMouse.containsMouse ? Theme.window : Theme.text
                                visible: thumb.hovered
                            }
                            MouseArea {
                                id: closeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: Tasks.close(thumb.modelData)
                            }
                        }
                    }

                    Item {
                        id: shot
                        anchors.top: header.bottom
                        anchors.topMargin: 6
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 16
                        height: parent.height - header.height - 18

                        ClippingRectangle {
                            anchors.centerIn: parent
                            width: view.width
                            height: view.height
                            radius: 6
                            color: "transparent"
                            visible: view.hasContent

                            ScreencopyView {
                                id: view
                                captureSource: root.visible ? thumb.modelData.wayland : null
                                live: true
                                constraintSize: Qt.size(shot.width, shot.height)
                            }
                        }

                        KIcon {
                            anchors.centerIn: parent
                            visible: !view.hasContent
                            name: root.group ? Tasks.iconOf(root.group) : ""
                            fallback: "application-x-executable"
                            implicitSize: 48
                        }
                    }

                    MouseArea {
                        id: thumbMouse
                        anchors.fill: parent
                        z: -1
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: m => {
                            if (m.button === Qt.MiddleButton) {
                                Tasks.close(thumb.modelData);
                                return;
                            }
                            Tasks.activate(thumb.modelData);
                            root.manager.hidePreview();
                        }
                    }
                }
            }
        }

        // Many windows: a list of titles instead
        Column {
            visible: root.listMode
            Layout.margins: 6
            spacing: 2

            Repeater {
                model: ScriptModel { values: root.listMode ? root.windows : [] }

                Item {
                    id: line
                    required property var modelData
                    width: 320
                    height: 32

                    HoverRect {
                        anchors.fill: parent
                        hovered: lineMouse.containsMouse
                        checked: Tasks.isActive(line.modelData)
                    }
                    KText {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        text: Tasks.titleOf(line.modelData)
                        color: Tasks.isMinimized(line.modelData) ? Theme.textMuted : Theme.text
                    }
                    MouseArea {
                        id: lineMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: m => {
                            if (m.button === Qt.MiddleButton) Tasks.close(line.modelData);
                            else { Tasks.activate(line.modelData); root.manager.hidePreview(); }
                        }
                    }
                }
            }
        }
    }
}
