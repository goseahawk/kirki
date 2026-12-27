import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import qs.common
import qs.services
import qs.popups
// kirkus: 2.4 GHz on or off for each saved network
import qs.kirkus

// Wi-Fi, wired and VPN connections (NetworkManager): the networks around
// you, the details of the ones you are on, saved networks and VPNs.
// Anything more goes to NetworkManager's own editor.
SettingsPage {
    id: page

    title: "Network"
    description: "Wi-Fi, wired and VPN connections."

    // The Wi-Fi network whose details are open
    property var expanded: null
    // Saved connections: [{ name, uuid, type, auto, active }]
    property var connections: []
    readonly property var savedWifi: connections.filter(c => c.type === "802-11-wireless")
    readonly property var vpns: connections.filter(c => c.type === "vpn" || c.type === "wireguard")
    // Connected devices: [{ device, type, connection, hw, ip4: [], gateway, dns: [], ip6: [] }]
    property var devices: []
    property string message: ""
    // A saved network about to be forgotten (asks again first)
    property string forgetting: ""
    readonly property string kirkshell: Quickshell.shellDir + "/../bin/kirkshell"

    onShown: {
        if (Net.wifi) Net.wifi.scannerEnabled = true;
        message = "";
        refresh();
    }
    onVisibleChanged: {
        if (visible) return;
        if (Net.wifi) Net.wifi.scannerEnabled = false;
        expanded = null;
        forgetting = "";
    }
    // (the window closed)
    Component.onDestruction: if (Net.wifi) Net.wifi.scannerEnabled = false

    function refresh() {
        connectionList.running = false;
        connectionList.running = true;
        deviceList.running = false;
        deviceList.running = true;
    }

    // nmcli -t: fields split by ":", with "\:" and "\\" inside them
    function fields(line) {
        const out = [];
        let cur = "";
        for (let i = 0; i < line.length; i++) {
            const c = line[i];
            if (c === "\\" && i + 1 < line.length) {
                cur += line[++i];
            } else if (c === ":") {
                out.push(cur);
                cur = "";
            } else {
                cur += c;
            }
        }
        out.push(cur);
        return out;
    }

    function readConnections(text) {
        const list = [];
        for (const line of text.split("\n")) {
            if (line === "") continue;
            const f = fields(line);
            if (f.length < 5) continue;
            list.push({ name: f[0], uuid: f[1], type: f[2], auto: f[3] === "yes", active: f[4] === "yes" });
        }
        list.sort((a, b) => (b.active - a.active) || a.name.localeCompare(b.name));
        // (only what changed: a new list makes all of its rows anew)
        if (JSON.stringify(list) !== JSON.stringify(connections)) connections = list;
    }

    function readDevices(text) {
        const list = [];
        for (const block of text.split(/\n\s*\n/)) {
            const d = { device: "", type: "", connection: "", hw: "", state: "", ip4: [], gateway: "", dns: [], ip6: [] };
            for (const line of block.split("\n")) {
                const f = fields(line);
                if (f.length < 2) continue;
                const key = f[0].replace(/\[\d+\]$/, "");
                const value = f.slice(1).join(":");
                if (value === "" || value === "--") continue;
                if (key === "GENERAL.DEVICE") d.device = value;
                else if (key === "GENERAL.TYPE") d.type = value;
                else if (key === "GENERAL.HWADDR") d.hw = value;
                else if (key === "GENERAL.STATE") d.state = value;
                else if (key === "GENERAL.CONNECTION") d.connection = value;
                else if (key === "IP4.ADDRESS") d.ip4.push(value);
                else if (key === "IP4.GATEWAY") d.gateway = value;
                else if (key === "IP4.DNS") d.dns.push(value);
                else if (key === "IP6.ADDRESS" && !value.startsWith("fe80")) d.ip6.push(value);
            }
            if (d.state.startsWith("100") && (d.type === "wifi" || d.type === "ethernet")) list.push(d);
        }
        if (JSON.stringify(list) !== JSON.stringify(devices)) devices = list;
    }

    // Run nmcli; show what went wrong, and read the connections again after
    function nmcli(args) {
        message = "";
        action.running = false;
        action.command = ["nmcli"].concat(args);
        action.running = true;
    }

    function editConnections() {
        Quickshell.execDetached(["sh", "-c",
            'if command -v nm-connection-editor >/dev/null 2>&1; then exec nm-connection-editor; else exec "$0" terminal nmtui edit; fi',
            kirkshell]);
    }

    Process {
        id: connectionList
        command: ["nmcli", "-t", "-f", "NAME,UUID,TYPE,AUTOCONNECT,ACTIVE", "connection", "show"]
        stdout: StdioCollector {
            onStreamFinished: page.readConnections(text)
        }
    }

    Process {
        id: deviceList
        command: ["nmcli", "-t", "-f", "GENERAL.DEVICE,GENERAL.TYPE,GENERAL.HWADDR,GENERAL.STATE,GENERAL.CONNECTION,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,IP6.ADDRESS", "device", "show"]
        stdout: StdioCollector {
            onStreamFinished: page.readDevices(text)
        }
    }

    Process {
        id: action
        stderr: StdioCollector {
            id: actionErrors
        }
        onExited: code => {
            if (code !== 0) page.message = actionErrors.text.trim().replace(/^Error: /, "") || "That didn't work.";
            refreshLater.restart();
        }
    }

    Timer {
        id: refreshLater
        interval: 600
        onTriggered: page.refresh()
    }

    // (connections come and go while the page is open)
    Timer {
        interval: 4000
        repeat: true
        running: page.visible
        onTriggered: page.refresh()
    }

    Note {
        Layout.leftMargin: 4
        visible: !Net.available
        color: Theme.negative
        font.pointSize: Theme.fontSize
        text: "NetworkManager is not running, so the networks can't be shown or changed here."
    }

    Note {
        Layout.leftMargin: 4
        visible: page.message !== ""
        color: Theme.negative
        font.pointSize: Theme.fontSize
        text: page.message
    }

    // ---- Wi-Fi
    Section {
        visible: Net.wifi !== null
        title: "Wi-Fi"
        note: Networking.wifiEnabled && Net.networks.length > 0 ? "Click a network to connect to it." : ""

        Card {
            SwitchRow {
                title: "Wi-Fi"
                note: !Networking.wifiHardwareEnabled ? "Wi-Fi is switched off on this computer (a key or switch on it, or airplane mode)." : ""
                checked: Networking.wifiEnabled
                onToggled: c => Networking.wifiEnabled = c
            }
        }

        ListBox {
            id: wifiList
            visible: Networking.wifiEnabled && Net.networks.length > 0

            Repeater {
                model: ScriptModel { values: Net.networks }

                Item {
                    id: wifiRow

                    required property var modelData
                    required property int index

                    width: wifiList.rowWidth
                    height: networkRow.implicitHeight + 4

                    RowLine { first: wifiRow.index === 0 }

                    NetworkRow {
                        id: networkRow
                        x: 2
                        y: 2
                        width: parent.width - 4
                        network: wifiRow.modelData
                        open: page.expanded === wifiRow.modelData
                        onRequestOpen: o => page.expanded = o ? wifiRow.modelData : null
                    }
                }
            }
        }

        Note {
            visible: Networking.wifiEnabled && Net.networks.length === 0
            text: "Looking for networks…"
        }
    }

    // ---- What you are connected to
    Section {
        visible: page.devices.length > 0 || (Net.wired !== null && !Net.wiredConnected)
        title: "Connections"

        Repeater {
            model: page.devices

            ListBox {
                id: deviceBox

                required property var modelData
                readonly property var d: modelData

                ColumnLayout {
                    width: deviceBox.rowWidth
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.margins: 8
                        Layout.bottomMargin: 2
                        spacing: 10

                        LineIcon {
                            name: deviceBox.d.type !== "wifi" ? "network"
                                : Net.activeWifi ? Net.signalIcon(Net.activeWifi.signalStrength) : "wifi"
                            size: 22
                        }
                        KText {
                            Layout.fillWidth: true
                            text: [deviceBox.d.type === "wifi" ? "Wi-Fi" : "Wired", deviceBox.d.connection].filter(t => t !== "").join(": ")
                            font.weight: Font.DemiBold
                        }
                        KText {
                            visible: deviceBox.d.type === "ethernet" && Net.wired !== null && Net.wired.linkSpeed > 0
                            text: Net.wired ? Net.wired.linkSpeed + " Mbit/s" : ""
                            color: Theme.textMuted
                        }
                    }

                    GridLayout {
                        Layout.leftMargin: 40
                        Layout.rightMargin: 8
                        Layout.bottomMargin: 8
                        columns: 2
                        columnSpacing: 14
                        rowSpacing: 2

                        // (label and value, row by row)
                        Repeater {
                            id: detailRows
                            model: [
                                ["IP address", deviceBox.d.ip4.map(a => a.replace(/\/\d+$/, "")).join(", ")],
                                ["IPv6 address", deviceBox.d.ip6.map(a => a.replace(/\/\d+$/, "")).join(", ")],
                                ["Gateway", deviceBox.d.gateway],
                                ["DNS", deviceBox.d.dns.join(", ")],
                                ["Hardware address", deviceBox.d.hw],
                                ["Device", deviceBox.d.device]
                            ].filter(r => r[1] !== "").reduce((all, r) => all.concat([{ label: true, text: r[0] }, { label: false, text: r[1] }]), [])

                            delegate: KText {
                                required property var modelData
                                Layout.fillWidth: !modelData.label
                                text: modelData.text
                                color: modelData.label ? Theme.textMuted : Theme.text
                                wrapMode: modelData.label ? Text.NoWrap : Text.WrapAnywhere
                                elide: Text.ElideNone
                            }
                        }
                    }
                }
            }
        }

        // a cable that is plugged in but not connected, or not plugged in
        Note {
            Layout.leftMargin: 4
            visible: Net.wired !== null && !Net.wiredConnected
            text: Net.wired && Net.wired.hasLink === false ? "Wired: no cable plugged in." : "Wired: not connected."
        }
    }

    // ---- Saved Wi-Fi networks
    Section {
        visible: page.savedWifi.length > 0
        title: "Saved networks"
        note: "Networks you have joined. Kirkshell joins them again when they are around, unless you turn that off."

        // kirkus: 2.4 GHz on or off for each (kirkus/WifiBands.qml)
        WifiBands {
            id: bands
            networks: page.savedWifi
        }
        Note {
            Layout.leftMargin: 4
            visible: bands.has5
            text: "Wi-Fi on 2.4 GHz can make Bluetooth headphones cut out. While they're connected, kirki switches to 5 GHz by itself if your network has it. Turn off 2.4 GHz to keep a network on 5 GHz all the time. (5 GHz doesn't reach as far.)"
        }

        ListBox {
            id: savedList

            Repeater {
                model: page.savedWifi

                Item {
                    id: saved

                    required property var modelData
                    required property int index

                    // kirkus: in a small window, the switches are under the name (there are two)
                    readonly property bool narrow: bands.has5 && width < 560

                    width: savedList.rowWidth
                    height: (narrow ? 76 : 44) + (bandSaid.visible ? bandSaid.height + 6 : 0)

                    RowLine { first: saved.index === 0 }

                    LineIcon {
                        id: savedIcon
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: forgetButton.verticalCenter
                        name: "wifi"
                        size: 20
                    }

                    KText {
                        id: savedName
                        anchors.left: savedIcon.right
                        anchors.leftMargin: 10
                        anchors.right: saved.narrow ? forgetButton.left : autoRow.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: forgetButton.verticalCenter
                        text: saved.modelData.name + (saved.modelData.active ? " (connected)" : "")
                    }

                    Row {
                        id: autoRow
                        x: saved.narrow ? savedName.x : forgetButton.x - 8 - width
                        y: (saved.narrow ? 54 : 22) - height / 2
                        spacing: 8

                        KText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Join automatically"
                            color: Theme.textMuted
                            font.pointSize: Theme.smallFontSize
                        }
                        KSwitch {
                            anchors.verticalCenter: parent.verticalCenter
                            checked: saved.modelData.auto
                            onToggled: c => page.nmcli(["connection", "modify", saved.modelData.uuid, "connection.autoconnect", c ? "yes" : "no"])
                        }
                        // kirkus: 2.4 GHz on or off
                        KText {
                            visible: bands.has5
                            anchors.verticalCenter: parent.verticalCenter
                            leftPadding: 8
                            text: "2.4 GHz"
                            color: Theme.textMuted
                            font.pointSize: Theme.smallFontSize
                        }
                        KSwitch {
                            visible: bands.has5
                            anchors.verticalCenter: parent.verticalCenter
                            checked: bands.on(saved.modelData)
                            onToggled: c => bands.set(saved.modelData, c)
                        }
                    }

                    // kirkus: how switching 2.4 GHz went, if there's something to say about it
                    Note {
                        id: bandSaid
                        x: savedName.x
                        y: saved.narrow ? 72 : 40
                        width: parent.width - x - 10
                        visible: text !== ""
                        text: bands.said(saved.modelData)
                        color: bands.failed ? Theme.negative : Theme.text
                    }

                    KButton {
                        id: forgetButton
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        y: 22 - height / 2
                        readonly property bool asking: page.forgetting === saved.modelData.uuid
                        text: asking ? "Forget It?" : "Forget"
                        primary: asking
                        onClicked: {
                            if (!asking) {
                                page.forgetting = saved.modelData.uuid;
                                forgetTimeout.restart();
                                return;
                            }
                            page.forgetting = "";
                            page.nmcli(["connection", "delete", saved.modelData.uuid]);
                        }
                    }
                }
            }
        }

        Timer {
            id: forgetTimeout
            interval: 4000
            onTriggered: page.forgetting = ""
        }
    }

    // ---- VPN
    Section {
        visible: page.vpns.length > 0
        title: "VPN"

        ListBox {
            id: vpnList

            Repeater {
                model: page.vpns

                Item {
                    id: vpn

                    required property var modelData
                    required property int index

                    width: vpnList.rowWidth
                    height: 44

                    RowLine { first: vpn.index === 0 }

                    LineIcon {
                        id: vpnIcon
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        name: "shield"
                        size: 20
                    }

                    KText {
                        anchors.left: vpnIcon.right
                        anchors.leftMargin: 10
                        anchors.right: vpnSwitch.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: vpn.modelData.name
                    }

                    KSwitch {
                        id: vpnSwitch
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        checked: vpn.modelData.active
                        onToggled: c => page.nmcli(["connection", c ? "up" : "down", vpn.modelData.uuid])
                    }
                }
            }
        }
    }

    // ---- Everything else
    Section {
        visible: Net.available
        title: "More"
        note: "To add a VPN, set a fixed IP address or change other details of a connection."

        KButton {
            text: "Edit Connections…"
            onClicked: page.editConnections()
        }
    }
}
