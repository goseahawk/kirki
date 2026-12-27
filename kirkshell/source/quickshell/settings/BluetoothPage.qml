import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import qs.common
import qs.services

// Bluetooth: on or off, whether other devices can find this computer, your
// devices (connect, disconnect, forget) and adding new ones.
SettingsPage {
    id: page

    title: "Bluetooth"
    description: "Headphones, speakers, keyboards, mice and other Bluetooth devices."

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool on: adapter !== null && adapter.enabled
    readonly property bool searching: adapter !== null && adapter.discovering
    readonly property var paired: {
        const list = Bluetooth.devices.values.filter(d => d.paired || d.bonded);
        list.sort((a, b) => (b.connected - a.connected) || nameOf(a).localeCompare(nameOf(b)));
        return list;
    }
    // Devices around, to pair with (while searching), named ones first
    readonly property var nearby: {
        const list = Bluetooth.devices.values.filter(d => !d.paired && !d.bonded && !d.blocked);
        list.sort((a, b) => (!!b.deviceName - !!a.deviceName) || nameOf(a).localeCompare(nameOf(b)));
        return list;
    }
    // A device about to be forgotten (asks again first)
    property var forgetting: null
    // The device being paired: once paired, it is trusted and connected
    property var pairingWith: null

    Connections {
        target: page.pairingWith
        function onPairedChanged() {
            const d = page.pairingWith;
            if (!d || !d.paired) return;
            page.pairingWith = null;
            d.trusted = true;
            d.connect();
        }
    }

    onVisibleChanged: {
        if (visible) return;
        if (searching) adapter.discovering = false;
        forgetting = null;
    }
    // (the window closed)
    Component.onDestruction: if (searching) adapter.discovering = false

    function nameOf(d) {
        return d.name || d.deviceName || d.address || "";
    }

    function statusOf(d) {
        if (d.pairing) return "Pairing…";
        if (d.state === BluetoothDeviceState.Connecting) return "Connecting…";
        if (d.state === BluetoothDeviceState.Disconnecting) return "Disconnecting…";
        const battery = d.batteryAvailable ? ", battery " + Math.round(d.battery * 100) + "%" : "";
        if (d.connected) return "Connected" + battery;
        if (!d.paired && !d.bonded) return "Not paired";
        return "Not connected";
    }

    Note {
        Layout.leftMargin: 4
        visible: page.adapter === null
        color: Theme.negative
        font.pointSize: Theme.fontSize
        text: "No Bluetooth found on this computer, or the Bluetooth service (bluetooth.service) is not running."
    }

    Card {
        visible: page.adapter !== null

        SwitchRow {
            title: "Bluetooth"
            checked: page.on
            onToggled: c => page.adapter.enabled = c
        }

        SwitchRow {
            visible: page.on
            title: "Let other devices find this computer"
            note: "As “" + (page.adapter ? page.adapter.name : "") + "”. You only need this to pair from the other device."
            checked: page.adapter !== null && page.adapter.discoverable
            onToggled: c => page.adapter.discoverable = c
        }
    }

    // ---- Your devices
    Section {
        visible: page.on
        title: "Devices"
        note: page.paired.length > 0 ? "" : "No devices paired yet. Use Add Device to pair one."

        ListBox {
            id: pairedList
            visible: page.paired.length > 0

            Repeater {
                model: ScriptModel { values: page.paired }

                Item {
                    id: dev

                    required property var modelData
                    required property int index
                    readonly property bool busy: modelData.pairing || modelData.state === BluetoothDeviceState.Connecting
                                                 || modelData.state === BluetoothDeviceState.Disconnecting
                    readonly property bool asking: page.forgetting === modelData

                    width: pairedList.rowWidth
                    height: 52

                    RowLine { first: dev.index === 0 }

                    LineIcon {
                        id: devIcon
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        name: dev.modelData.icon
                        fallback: "bluetooth"
                        size: 22
                    }

                    Column {
                        anchors.left: devIcon.right
                        anchors.leftMargin: 10
                        anchors.right: buttons.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter

                        KText {
                            width: parent.width
                            text: page.nameOf(dev.modelData)
                            font.weight: dev.modelData.connected ? Font.DemiBold : Font.Normal
                        }
                        KText {
                            width: parent.width
                            text: page.statusOf(dev.modelData)
                            color: Theme.textMuted
                            font.pointSize: Theme.smallFontSize
                        }
                    }

                    Row {
                        id: buttons
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        KButton {
                            enabled: !dev.busy
                            text: dev.modelData.connected ? "Disconnect" : "Connect"
                            onClicked: {
                                if (dev.modelData.connected) dev.modelData.disconnect();
                                else dev.modelData.connect();
                            }
                        }
                        KButton {
                            text: dev.asking ? "Forget It?" : "Forget"
                            primary: dev.asking
                            onClicked: {
                                if (!dev.asking) {
                                    page.forgetting = dev.modelData;
                                    forgetTimeout.restart();
                                    return;
                                }
                                page.forgetting = null;
                                dev.modelData.forget();
                            }
                        }
                    }
                }
            }
        }

        Timer {
            id: forgetTimeout
            interval: 4000
            onTriggered: page.forgetting = null
        }
    }

    // ---- Adding a device
    Section {
        visible: page.on
        title: "Add a device"
        note: page.searching
              ? "Put the device in pairing mode (see its manual), then click Pair. If it shows a code, check that it matches the one on this screen."
              : "Look for devices around you to pair with."

        KButton {
            text: page.searching ? "Stop Looking" : "Add Device…"
            icon: page.searching ? "x" : "plus"
            onClicked: page.adapter.discovering = !page.searching
        }

        ListBox {
            id: nearbyList
            visible: page.searching && page.nearby.length > 0

            Repeater {
                model: ScriptModel { values: page.searching ? page.nearby : [] }

                Item {
                    id: near

                    required property var modelData
                    required property int index

                    width: nearbyList.rowWidth
                    height: 48

                    RowLine { first: near.index === 0 }

                    LineIcon {
                        id: nearIcon
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        name: near.modelData.icon
                        fallback: "bluetooth"
                        size: 22
                    }

                    KText {
                        anchors.left: nearIcon.right
                        anchors.leftMargin: 10
                        anchors.right: pairButton.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: page.nameOf(near.modelData)
                        color: near.modelData.deviceName ? Theme.text : Theme.textMuted
                    }

                    KButton {
                        id: pairButton
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: near.modelData.pairing ? "Cancel" : "Pair"
                        primary: !near.modelData.pairing
                        onClicked: {
                            if (near.modelData.pairing) {
                                near.modelData.cancelPair();
                                return;
                            }
                            page.pairingWith = near.modelData;
                            near.modelData.pair();
                        }
                    }
                }
            }
        }

        Note {
            visible: page.searching && page.nearby.length === 0
            text: "Looking…"
        }
    }
}
