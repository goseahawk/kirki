import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.common
import qs.services

// The Alt+Tab window list: a live picture of each window, in a grid
PanelWindow {
    id: root

    screen: Switcher.screen
    visible: Switcher.active && Switcher.screen !== null
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kirkshell-switcher"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property int columns: Math.max(1, Math.min(Switcher.windows.length, 5,
                                                        screen ? Math.floor((screen.width - 32 - pad * 2) / cellWidth) : 5))
    // (counted, as the grid has no size yet when this opens)
    readonly property int rows: Math.ceil(Switcher.windows.length / columns)
    readonly property int cellWidth: 230
    readonly property int cellHeight: 178
    // (room for the shadow)
    readonly property int pad: 18

    implicitWidth: Math.max(320, columns * cellWidth + 32) + pad * 2
    implicitHeight: rows * cellHeight + title.implicitHeight + 52 + pad * 2

    mask: Region { item: frame }

    Frame {
        id: frame
        anchors.fill: parent
        anchors.margins: root.pad
        radius: Theme.hugeRadius
        color: Theme.glassSurface
    }

    GridLayout {
        id: grid
        // (in the middle: one window is narrower than the frame)
        x: Math.round((root.width - root.columns * root.cellWidth) / 2)
        y: root.pad + 16
        columns: root.columns
        rowSpacing: 0
        columnSpacing: 0

        Repeater {
            model: Switcher.windows

            Item {
                id: cell
                required property var modelData
                required property int index
                readonly property bool selected: Switcher.index === index
                readonly property var entry: Tasks.entryOf(modelData)

                implicitWidth: root.cellWidth
                implicitHeight: root.cellHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: Theme.bigRadius
                    color: cell.selected ? Theme.accentSoft : cellMouse.containsMouse ? Theme.hover : "transparent"
                    border.width: cell.selected ? 2 : 0
                    border.color: Theme.accent
                }

                Item {
                    id: shot
                    x: 14
                    y: 12
                    width: parent.width - 28
                    height: parent.height - 50

                    ClippingRectangle {
                        anchors.centerIn: parent
                        width: view.width
                        height: view.height
                        radius: 6
                        color: "transparent"
                        visible: view.hasContent

                        ScreencopyView {
                            id: view
                            captureSource: root.visible ? cell.modelData.wayland : null
                            live: true
                            constraintSize: Qt.size(shot.width, shot.height)
                        }
                    }

                    KIcon {
                        anchors.centerIn: parent
                        visible: !view.hasContent
                        name: cell.entry ? cell.entry.icon : Tasks.appIdOf(cell.modelData)
                        fallback: "application-x-executable"
                        implicitSize: 64
                    }
                }

                RowLayout {
                    x: 14
                    width: parent.width - 28
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 12
                    spacing: 6

                    KIcon {
                        name: cell.entry ? cell.entry.icon : Tasks.appIdOf(cell.modelData)
                        fallback: "application-x-executable"
                        implicitSize: 20
                    }
                    KText {
                        text: Tasks.titleOf(cell.modelData)
                        Layout.fillWidth: true
                        color: Tasks.isMinimized(cell.modelData) && !cell.selected ? Theme.textMuted : Theme.text
                    }
                }

                MouseArea {
                    id: cellMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: Switcher.pick(cell.index)
                }
            }
        }
    }

    KText {
        id: title
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.pad + 16
        width: frame.width - 40
        horizontalAlignment: Text.AlignHCenter
        text: Switcher.current ? Tasks.titleOf(Switcher.current) : ""
        font.weight: Font.DemiBold
    }
}
