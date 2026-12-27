import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking
import qs.common
import qs.services
// kirkus: its updates
import qs.kirkus

// Quick settings, from the status button on the panel: the battery,
// buttons for Kirkshell Settings, locking and leaving, tiles to turn Wi-Fi,
// Bluetooth, Do Not Disturb and dark mode on and off, the volume and the
// screens. The arrows on the tiles and the sound row open the full pop-ups
// (networks, devices, sound outputs), which have a way back here.
PanelPopup {
    id: root

    popupName: "quick"
    popupWidth: 360
    popupHeight: col.implicitHeight + 32
    radius: Theme.hugeRadius

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var connected: adapter && adapter.enabled ? Bluetooth.devices.values.filter(d => d.connected) : []
    // Dark mode was asked for before the color schemes were read
    property int modeWanted: -1

    readonly property string screensText: {
        const mons = Displays.monitors || [];
        const on = mons.filter(m => !m.disabled).length;
        const laptopOff = mons.some(m => Displays.isInternal(m.name) && m.disabled);
        if (mons.length === 0) return "Screens";
        return (on === 1 ? "1 screen on" : on + " screens on") + (laptopOff ? ", laptop screen off" : "");
    }

    onOpened: if (!Appearance.loaded) Appearance.load()

    Connections {
        target: Appearance
        function onLoadedChanged() {
            if (Appearance.loaded && root.modeWanted >= 0) {
                Appearance.setMode(root.modeWanted === 1);
                root.modeWanted = -1;
            }
        }
    }

    function setDark(on) {
        if (Appearance.loaded) Appearance.setMode(on);
        else {
            modeWanted = on ? 1 : 0;
            Appearance.load();
        }
    }

    // One of the full pop-ups, in this one's place (its back button comes
    // back here)
    function openDetail(name) {
        Ui.open(name, root.targetScreen, Ui.popupX, null, "quick");
    }

    ColumnLayout {
        id: col
        x: 16
        y: 16
        width: parent.width - 32
        spacing: 14

        // The battery (or who you are), and Settings, Lock and Power
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Item {
                Layout.fillWidth: true
                implicitHeight: 44

                HoverRect {
                    anchors.fill: parent
                    visible: headerMouse.enabled
                    hovered: headerMouse.containsMouse
                    pressed: headerMouse.pressed
                }

                Row {
                    id: header
                    anchors.verticalCenter: parent.verticalCenter
                    x: 6
                    spacing: 10

                    LineIcon {
                        id: headerIcon
                        anchors.verticalCenter: parent.verticalCenter
                        name: Power.hasBattery ? Power.icon : "user"
                        size: 22
                        color: Power.low ? Theme.negative : Theme.text
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: header.parent.width - headerIcon.width - header.spacing - header.x * 2
                        spacing: 0

                        KText {
                            width: parent.width
                            text: Power.hasBattery ? Power.percent + "%" : User.name
                            font.pointSize: Theme.fontSize + 2
                            font.weight: Font.DemiBold
                        }
                        KText {
                            width: parent.width
                            visible: text !== ""
                            text: Power.hasBattery ? Power.status : ""
                            color: Theme.textMuted
                            font.pointSize: Theme.smallFontSize
                        }
                    }
                }

                MouseArea {
                    id: headerMouse
                    anchors.fill: parent
                    enabled: Power.hasBattery || Brightness.available
                    hoverEnabled: true
                    onClicked: root.openDetail("battery")
                }
            }

            RoundButton {
                size: 38
                iconSize: 18
                icon: "settings"
                tooltip: "Kirkshell Settings"
                onClicked: { Ui.close(); Ui.openSettings(); }
            }
            RoundButton {
                size: 38
                iconSize: 18
                icon: "lock"
                tooltip: "Lock"
                onClicked: { Ui.close(); Session.lock(); }
            }
            RoundButton {
                size: 38
                iconSize: 18
                icon: "power"
                tooltip: "Sleep, restart, shut down or log out"
                onClicked: { Ui.close(); Session.showLogout("logout"); }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 10
            rowSpacing: 10

            // Wi-Fi, or the wired network on a computer without Wi-Fi
            Tile {
                visible: Net.available
                icon: Net.wifi ? Net.wifiIcon : Net.icon
                title: Net.wifi ? "Wi-Fi" : "Network"
                subtitle: Net.wifi && !Networking.wifiEnabled ? "Off"
                        : Net.activeWifi ? Net.activeWifi.name
                        : Net.wiredConnected && !Net.wifi ? "Wired"
                        : Net.connecting ? "Connecting…" : "Not connected"
                on: Net.wifi ? Networking.wifiEnabled : Net.wiredConnected
                detail: true
                onToggled: {
                    if (Net.wifi) Networking.wifiEnabled = !Networking.wifiEnabled;
                    else root.openDetail("network");
                }
                onDetailClicked: root.openDetail("network")
            }

            Tile {
                visible: root.adapter !== null
                icon: "bluetooth"
                title: "Bluetooth"
                subtitle: !root.adapter || !root.adapter.enabled ? "Off"
                        : root.connected.length === 1 ? (root.connected[0].name || root.connected[0].deviceName)
                        : root.connected.length > 1 ? root.connected.length + " devices" : "On"
                on: !!root.adapter && root.adapter.enabled
                detail: true
                onToggled: if (root.adapter) root.adapter.enabled = !root.adapter.enabled
                onDetailClicked: root.openDetail("bluetooth")
            }

            Tile {
                icon: "bell-off"
                title: "Do Not Disturb"
                subtitle: Notifs.dnd ? "On" : "Off"
                on: Notifs.dnd
                onToggled: Notifs.setDnd(!Notifs.dnd)
            }

            Tile {
                icon: "contrast"
                title: "Dark Mode"
                subtitle: Theme.dark ? "On" : "Off"
                on: Theme.dark
                onToggled: root.setDark(!Theme.dark)
            }
        }

        // The volume, and where the sound goes
        ColumnLayout {
            Layout.fillWidth: true
            visible: Audio.ready
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                IconButton {
                    icon: Audio.volumeIcon(Audio.volume, Audio.muted)
                    iconSize: 18
                    tooltip: Audio.muted ? "Unmute" : "Mute"
                    onClicked: Audio.toggleMute()
                }

                KSlider {
                    Layout.fillWidth: true
                    value: Audio.volume
                    muted: Audio.muted
                    onMoved: v => Audio.setVolume(v)
                }

                KText {
                    Layout.preferredWidth: 40
                    horizontalAlignment: Text.AlignRight
                    text: Audio.muted ? "Muted" : Math.round(Audio.volume * 100) + "%"
                    color: Theme.textMuted
                    font.features: { "tnum": 1 }
                }
            }

            ListRow {
                Layout.fillWidth: true
                icon: "speaker"
                text: Audio.nameOf(Audio.sink)
                onClicked: root.openDetail("volume")
            }
        }

        // The laptop screen's brightness
        RowLayout {
            Layout.fillWidth: true
            visible: Brightness.available
            spacing: 8

            LineIcon {
                Layout.leftMargin: 7
                Layout.rightMargin: 7
                name: "sun"
                size: 18
            }

            KSlider {
                Layout.fillWidth: true
                Layout.rightMargin: 48
                value: Brightness.value
                from: 0.05
                onMoved: v => Brightness.set(v)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.line
        }

        ListRow {
            Layout.fillWidth: true
            icon: "monitor"
            text: root.screensText
            onClicked: { Ui.close(); Ui.openSettings("displays"); }
        }

        // kirkus: its updates (kirkus/UpdateRow.qml)
        UpdateRow {
            Layout.fillWidth: true
        }
    }

    // A tile that turns something on and off; with an arrow at its right
    // end for more (`detail`)
    component Tile: Item {
        id: tile

        property string icon: ""
        property string title: ""
        property string subtitle: ""
        property bool on: false
        property bool detail: false
        readonly property color ink: on ? Theme.accentText : Theme.text
        readonly property bool hovered: mainMouse.containsMouse || moreMouse.containsMouse
        signal toggled
        signal detailClicked

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 62

        Rectangle {
            anchors.fill: parent
            radius: Theme.bigRadius
            color: tile.on ? (tile.hovered ? Theme.accentFillHover : Theme.accentFill)
                           : Theme.alpha(Theme.text, tile.hovered ? 0.12 : 0.07)
            Behavior on color { ColorAnimation { duration: Theme.shortAnim } }
        }

        LineIcon {
            id: tileIcon
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            name: tile.icon
            size: 20
            color: tile.ink
        }

        Column {
            anchors.left: tileIcon.right
            anchors.leftMargin: 10
            anchors.right: tile.detail ? divider.left : parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0

            KText {
                width: parent.width
                text: tile.title
                color: tile.ink
                font.weight: Font.DemiBold
            }
            KText {
                width: parent.width
                text: tile.subtitle
                color: tile.on || tile.hovered ? tile.ink : Theme.textMuted
                font.pointSize: Theme.smallFontSize
            }
        }

        MouseArea {
            id: mainMouse
            anchors.left: parent.left
            anchors.right: tile.detail ? divider.left : parent.right
            height: parent.height
            hoverEnabled: true
            onClicked: tile.toggled()
        }

        Rectangle {
            id: divider
            visible: tile.detail
            anchors.right: more.left
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: parent.height - 24
            color: Theme.alpha(tile.ink, 0.25)
        }

        Item {
            id: more
            visible: tile.detail
            anchors.right: parent.right
            width: tile.detail ? 34 : 0
            height: parent.height

            LineIcon {
                anchors.centerIn: parent
                name: "chevron-right"
                size: 16
                color: tile.ink
            }

            MouseArea {
                id: moreMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: tile.detailClicked()
            }
        }
    }

    // A row with an icon, words and an arrow, that opens something
    component ListRow: Item {
        id: lr

        property string icon: ""
        property string text: ""
        signal clicked

        implicitHeight: 38

        HoverRect {
            anchors.fill: parent
            hovered: lrMouse.containsMouse
            pressed: lrMouse.pressed
        }

        LineIcon {
            id: lrIcon
            x: 7
            anchors.verticalCenter: parent.verticalCenter
            name: lr.icon
            size: 18
        }

        KText {
            anchors.left: lrIcon.right
            anchors.leftMargin: 15
            anchors.right: lrArrow.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: lr.text
        }

        LineIcon {
            id: lrArrow
            anchors.right: parent.right
            anchors.rightMargin: 9
            anchors.verticalCenter: parent.verticalCenter
            name: "chevron-right"
            size: 16
        }

        MouseArea {
            id: lrMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: lr.clicked()
        }
    }
}
