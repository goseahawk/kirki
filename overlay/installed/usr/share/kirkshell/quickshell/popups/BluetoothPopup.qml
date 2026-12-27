import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import qs.common

// Bluetooth on/off and your devices: click one to connect or disconnect it
PanelPopup {
    id: root

    popupName: "bluetooth"
    popupWidth: 380
    // (with room for new devices while looking for them, so the rows stay
    // where they are as some are found)
    popupHeight: !on ? col.implicitHeight + 32
                     : Math.min(460, Math.max(searching ? 360 : 0, col.implicitHeight + Math.max(1, devices.length) * 54 + 30))
    radius: Theme.hugeRadius

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool on: adapter !== null && adapter.enabled
    readonly property bool searching: on && adapter.discovering
    readonly property var devices: {
        const list = Bluetooth.devices.values.filter(d => d.paired || d.connected || (adapter && adapter.discovering && d.name));
        list.sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || (a.name || "").localeCompare(b.name || ""));
        return list;
    }

    onShownChanged: if (!shown && adapter && adapter.discovering) adapter.discovering = false

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 16
        spacing: 6

        PopupHeader {
            title: "Bluetooth"
            KSwitch {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.adapter !== null
                checked: root.on
                onToggled: on => { if (root.adapter) root.adapter.enabled = on; }
            }
            RoundButton {
                icon: "settings"
                tooltip: "Bluetooth Settings"
                onClicked: { Ui.close(); Ui.openSettings("bluetooth"); }
            }
        }

        KText {
            visible: root.adapter === null
            text: "No Bluetooth adapter found"
            color: Theme.textMuted
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 14
            Layout.bottomMargin: 14
        }

        KText {
            visible: root.adapter !== null && !root.on
            text: "Bluetooth is off"
            color: Theme.textMuted
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 14
            Layout.bottomMargin: 14
        }

        ListView {
            id: list
            visible: root.on
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            model: ScriptModel { values: root.devices }
            boundsBehavior: Flickable.StopAtBounds

            footer: KText {
                readonly property bool nothingYet: root.searching && root.devices.every(d => d.paired || d.connected)
                visible: nothingYet
                width: list.width
                height: nothingYet ? Math.max(60, list.height - root.devices.length * 54) : 0
                text: "Put the device in pairing mode,\nand it will show up here."
                color: Theme.textMuted
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }

            delegate: Item {
                id: row
                required property var modelData
                width: list.width
                height: 52

                HoverRect {
                    anchors.fill: parent
                    hovered: rowMouse.containsMouse
                    checked: row.modelData.connected
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        const d = row.modelData;
                        if (d.connected) d.disconnect();
                        else if (d.paired) d.connect();
                        else if (!d.pairing) d.pair();
                    }
                }

                // Newly paired devices are trusted and connected
                Connections {
                    target: row.modelData
                    function onPairedChanged() {
                        if (!row.modelData.paired) return;
                        row.modelData.trusted = true;
                        row.modelData.connect();
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    LineIcon {
                        name: row.modelData.icon
                        fallback: "bluetooth"
                        size: 22
                    }
                    ColumnLayout {
                        spacing: 0
                        Layout.fillWidth: true
                        KText {
                            text: row.modelData.name || row.modelData.deviceName || row.modelData.address
                            Layout.fillWidth: true
                        }
                        KText {
                            text: {
                                const d = row.modelData;
                                if (d.state === BluetoothDeviceState.Connecting) return "Connecting…";
                                if (d.state === BluetoothDeviceState.Disconnecting) return "Disconnecting…";
                                if (d.connected) return "Connected" + (d.batteryAvailable ? " · Battery " + Math.round(d.battery * 100) + "%" : "");
                                if (d.pairing) return "Pairing…";
                                return d.paired ? "Not connected" : "Click to pair";
                            }
                            color: Theme.textMuted
                            font.pointSize: Theme.smallFontSize
                            Layout.fillWidth: true
                        }
                    }
                }
            }

            KText {
                anchors.centerIn: parent
                visible: list.count === 0 && !root.searching
                text: "No devices"
                color: Theme.textMuted
            }
        }

        PillButton {
            visible: root.on
            Layout.topMargin: 4
            Layout.alignment: Qt.AlignRight
            text: root.searching ? "Stop Looking" : "Add Device…"
            icon: root.searching ? "x" : "plus"
            onClicked: root.adapter.discovering = !root.searching
        }
    }
}
