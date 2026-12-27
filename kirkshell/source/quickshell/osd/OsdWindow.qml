import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// The volume or brightness, shown for a moment at the bottom of the screen
// as it changes
PanelWindow {
    id: root

    screen: Osd.screen
    visible: Osd.visible && Osd.screen !== null
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kirkshell-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors.bottom: true
    margins.bottom: 32
    implicitWidth: 376
    implicitHeight: 92

    // Clicks go through to what is below
    mask: Region {}

    Frame {
        anchors.fill: parent
        // (room for the shadow)
        anchors.margins: 18
        radius: height / 2
        color: Theme.glassSurface

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            spacing: 14

            LineIcon {
                name: Osd.icon
                size: 24
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 6
                radius: 3
                color: Theme.alpha(Theme.text, 0.15)

                Rectangle {
                    width: parent.width * Math.min(1, Osd.value)
                    height: parent.height
                    radius: 3
                    color: Osd.muted ? Theme.textMuted : Theme.accent
                    Behavior on width { NumberAnimation { duration: 90 } }
                }
            }

            KText {
                text: Osd.label
                horizontalAlignment: Text.AlignRight
                Layout.preferredWidth: 48
                font.features: { "tnum": 1 }
            }
        }
    }
}
