import QtQuick
import Quickshell.Bluetooth
import qs.common
import qs.services
// kirkus: its updates
import qs.kirkus

// The status button: network, Bluetooth (while a device is connected),
// sound and the battery in one pill. Click for quick settings; scroll to
// change the volume, middle-click to mute.
Item {
    id: root

    required property var panel
    readonly property bool open: Ui.popup === "quick" && Ui.popupScreen === panel.screen
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var connectedDevices: adapter && adapter.enabled ? Bluetooth.devices.values.filter(d => d.connected) : []

    implicitWidth: pill.width + 4
    implicitHeight: panel.thickness

    Rectangle {
        id: pill
        anchors.centerIn: parent
        width: icons.implicitWidth + 22
        height: Math.min(root.panel.thickness - 12, 34)
        radius: height / 2
        color: root.open ? Theme.accentSoft
             : mouse.pressed ? Theme.alpha(Theme.text, 0.18)
             : mouse.containsMouse ? Theme.alpha(Theme.text, 0.12) : Theme.alpha(Theme.text, 0.06)
        Behavior on color { ColorAnimation { duration: Theme.shortAnim } }

        Row {
            id: icons
            anchors.centerIn: parent
            spacing: 9

            // kirkus: its updates (kirkus/UpdateIcon.qml)
            UpdateIcon {
                anchors.verticalCenter: parent.verticalCenter
                size: root.panel.lineIconSize
            }

            LineIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: Net.available
                name: Net.icon
                size: root.panel.lineIconSize
            }

            LineIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.connectedDevices.length > 0
                name: "bluetooth"
                size: root.panel.lineIconSize
            }

            LineIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: Audio.ready
                name: Audio.volumeIcon(Audio.volume, Audio.muted)
                size: root.panel.lineIconSize
            }

            Row {
                anchors.verticalCenter: parent.verticalCenter
                visible: Power.hasBattery
                spacing: 4

                LineIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: Power.icon
                    size: root.panel.lineIconSize
                    color: Power.low ? Theme.negative : Theme.text
                }

                KText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Power.percent + "%"
                    font.features: { "tnum": 1 }
                }
            }

            // With none of those (no network, sound or battery known yet)
            LineIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: !Net.available && !Audio.ready && !Power.hasBattery
                name: "settings"
                size: root.panel.lineIconSize
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: m => {
            if (m.button === Qt.MiddleButton) {
                Audio.toggleMute();
                Osd.showVolume();
            } else {
                root.panel.togglePopup("quick", root);
            }
        }
        onWheel: w => {
            const steps = wheelSteps.take(w);
            if (steps !== 0 && Audio.ready) Audio.changeVolume(steps);
        }
    }

    WheelSteps { id: wheelSteps }

    Tooltip {
        target: root
        show: mouse.containsMouse && !root.open
        text: "Quick Settings"
        subtext: [
            Kirkus.text,    // kirkus: its updates
            Net.available ? Net.status : "",
            Audio.ready ? (Audio.muted ? "Sound muted" : "Volume at " + Math.round(Audio.volume * 100) + "%") : "",
            Power.hasBattery ? "Battery at " + Power.percent + "%, " + Power.status.charAt(0).toLowerCase() + Power.status.slice(1) : ""
        ].filter(t => t !== "").join("\n")
    }
}
