import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking
import qs.common
import qs.services

// Networks: Wi-Fi on/off and the networks around you. Click a network to
// connect.
PanelPopup {
    id: root

    popupName: "network"
    wantsKeyboard: true
    popupWidth: 400
    popupHeight: list.visible ? Math.max(340, Math.min(540, col.implicitHeight + list.contentHeight + 32)) : col.implicitHeight + 32
    radius: Theme.hugeRadius

    // The network whose details (connect button, password) are open
    property var expanded: null

    onOpened: {
        expanded = null;
        if (Net.wifi) Net.wifi.scannerEnabled = true;
    }
    onShownChanged: if (!shown && Net.wifi) Net.wifi.scannerEnabled = false

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 16
        spacing: 6

        PopupHeader {
            title: "Networks"
            KSwitch {
                anchors.verticalCenter: parent.verticalCenter
                visible: Net.wifi !== null
                checked: Networking.wifiEnabled
                onToggled: on => Networking.wifiEnabled = on
            }
            RoundButton {
                icon: "settings"
                tooltip: "Network Settings"
                onClicked: { Ui.close(); Ui.openSettings("network"); }
            }
        }

        // Wired connection
        Item {
            visible: Net.wired !== null
            Layout.fillWidth: true
            implicitHeight: 48

            HoverRect {
                anchors.fill: parent
                checked: Net.wiredConnected
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 10

                LineIcon {
                    name: Net.wiredConnected ? "network" : "unplug"
                    size: 22
                }
                ColumnLayout {
                    spacing: 0
                    Layout.fillWidth: true
                    KText { text: "Wired connection"; Layout.fillWidth: true }
                    KText {
                        text: {
                            const w = Net.wired;
                            if (!w) return "";
                            if (w.connected) return "Connected" + (w.linkSpeed > 0 ? ", " + w.linkSpeed + " Mbit/s" : "");
                            return w.hasLink === false ? "Cable unplugged" : "Not connected";
                        }
                        color: Net.wiredConnected ? Theme.text : Theme.textMuted
                        font.pointSize: Theme.smallFontSize
                        Layout.fillWidth: true
                    }
                }
            }
        }

        KText {
            visible: !Net.available
            text: "NetworkManager is not running"
            color: Theme.textMuted
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 14
            Layout.bottomMargin: 14
        }

        KText {
            visible: Net.wifi !== null && !Networking.wifiEnabled
            text: Networking.wifiHardwareEnabled ? "Wi-Fi is off" : "Wi-Fi is switched off on this computer"
            color: Theme.textMuted
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 14
            Layout.bottomMargin: 14
        }

        ListView {
            id: list
            visible: Net.wifi !== null && Networking.wifiEnabled
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            // (the rows stay as the networks change: a password may be half typed)
            model: ScriptModel { values: Net.networks }
            boundsBehavior: Flickable.StopAtBounds

            delegate: NetworkRow {
                required property var modelData
                network: modelData
                width: list.width
                open: root.expanded === modelData
                onRequestOpen: o => root.expanded = o ? modelData : null
            }
        }
    }
}
