import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.common
import qs.services

// Power and Battery: charge, power profile, brightness, and blocking
// sleep
PanelPopup {
    id: root

    popupName: "battery"
    popupWidth: 380
    popupHeight: col.implicitHeight + 34
    radius: Theme.hugeRadius

    onOpened: Brightness.refresh()

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 16
        spacing: 14

        PopupHeader {
            title: Power.hasBattery ? "Power and Battery" : "Brightness"
            RoundButton {
                icon: "settings"
                tooltip: "Power Settings"
                onClicked: { Ui.close(); Ui.openSettings("power"); }
            }
        }

        // Battery
        RowLayout {
            visible: Power.hasBattery
            Layout.fillWidth: true
            Layout.leftMargin: 4
            spacing: 12

            LineIcon {
                name: Power.icon
                size: 32
                color: Power.low ? Theme.negative : Theme.text
            }
            ColumnLayout {
                spacing: 0
                Layout.fillWidth: true
                KText {
                    text: "Battery " + Power.percent + "%"
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }
                KText {
                    text: Power.status
                    color: Theme.textMuted
                    Layout.fillWidth: true
                }
            }
        }

        // Power profile
        ColumnLayout {
            visible: Power.hasProfiles
            Layout.fillWidth: true
            spacing: 6

            Caption { text: "Power profile" }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: [
                        { name: "Power Save", value: PowerProfile.PowerSaver, icon: "leaf" },
                        { name: "Balanced", value: PowerProfile.Balanced, icon: "scale" },
                        { name: "Performance", value: PowerProfile.Performance, icon: "gauge" }
                    ]

                    IconButton {
                        required property var modelData
                        visible: modelData.value !== PowerProfile.Performance || Power.hasPerformance
                        Layout.fillWidth: true
                        flat: false
                        icon: modelData.icon
                        iconSize: 16
                        text: modelData.name
                        checked: Power.profile === modelData.value
                        onClicked: Power.setProfile(modelData.value)
                    }
                }
            }
        }

        // Screen brightness
        ColumnLayout {
            visible: Brightness.available
            Layout.fillWidth: true
            spacing: 2

            Caption { text: "Screen brightness" }
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                spacing: 8
                LineIcon { name: "sun"; size: 18 }
                KSlider {
                    Layout.fillWidth: true
                    value: Brightness.value
                    from: 0.01
                    step: 0.01
                    onMoved: v => Brightness.set(v)
                }
                KText {
                    text: Math.round(Brightness.value * 100) + "%"
                    horizontalAlignment: Text.AlignRight
                    Layout.preferredWidth: 40
                }
            }
        }

        // Keyboard backlight
        ColumnLayout {
            visible: Brightness.keyboardAvailable
            Layout.fillWidth: true
            spacing: 2

            Caption { text: "Keyboard brightness" }
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                spacing: 8
                LineIcon { name: "keyboard-light"; size: 18 }
                KSlider {
                    Layout.fillWidth: true
                    value: Brightness.keyboard
                    step: 0.05
                    onMoved: v => Brightness.setKeyboard(v)
                }
                KText {
                    text: Math.round(Brightness.keyboard * 100) + "%"
                    horizontalAlignment: Text.AlignRight
                    Layout.preferredWidth: 40
                }
            }
        }

        // Keep the computer awake (for presentations, long downloads...)
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            spacing: 10

            ColumnLayout {
                spacing: 0
                Layout.fillWidth: true
                KText { text: "Block sleep and screen locking"; Layout.fillWidth: true }
                KText {
                    text: inhibitor.running ? "Your computer will stay awake" : "Sleep and locking happen as usual"
                    color: Theme.textMuted
                    font.pointSize: Theme.smallFontSize
                    Layout.fillWidth: true
                }
            }
            KSwitch {
                checked: inhibitor.running
                onToggled: on => inhibitor.running = on
            }
        }
    }

    component Caption: KText {
        Layout.leftMargin: 4
        color: Theme.textMuted
        font.pointSize: Theme.smallFontSize
        font.weight: Font.DemiBold
    }

    // Lives in the shell, not the pop-up, so it lasts after closing it
    property Process inhibitor: Inhibitor.process
}
