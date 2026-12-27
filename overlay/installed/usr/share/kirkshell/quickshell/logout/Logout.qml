import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// The log out screen (Ctrl+Alt+Del, the power button, or Power in the
// launcher): big tiles over the blurred desktop. Pick one, or wait 30
// seconds for the one in the accent color. Apps are asked to close first.
// Light words on dark, in light mode too.
PanelWindow {
    id: root

    required property var modelData
    readonly property bool main: Ui.logoutScreen === null ? modelData === Quickshell.screens[0] : modelData === Ui.logoutScreen
    property int countdown: 30
    property string selected: Session.logoutDefault
    readonly property color dimmed: "#d9d4cb"

    screen: modelData
    visible: Ui.logoutVisible && !Session.locked
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kirkshell-logout"
    WlrLayershell.keyboardFocus: main ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    readonly property var actions: [
        { key: "suspend", text: "Sleep", icon: "moon" },
        { key: "reboot", text: "Restart", icon: "rotate-cw" },
        { key: "shutdown", text: "Shut Down", icon: "power" },
        { key: "logout", text: "Log Out", icon: "log-out" }
    ]

    function run(key) {
        if (key === "suspend") {
            Ui.logoutVisible = false;
            Session.suspend();
        } else {
            Session.leave(key);
        }
    }

    function cancel() {
        Session.cancel();
        Ui.logoutVisible = false;
    }

    onVisibleChanged: {
        if (!visible) return;
        countdown = 30;
        selected = Session.logoutDefault;
        focusScope.forceActiveFocus();
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.visible && root.main && !Session.closingApps
        onTriggered: {
            root.countdown--;
            if (root.countdown <= 0) {
                stop();
                root.run(root.selected);
            }
        }
    }

    // (Hyprland blurs what is behind)
    Rectangle {
        anchors.fill: parent
        color: Theme.alpha(Theme.ink, !Theme.glass ? 1 : Theme.dark ? 0.7 : 0.8)
        opacity: root.visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.longAnim } }

        MouseArea {
            anchors.fill: parent
            onClicked: if (!Session.closingApps) root.cancel()
        }
    }

    FocusScope {
        id: focusScope
        anchors.fill: parent
        visible: root.main
        focus: true

        Keys.onEscapePressed: root.cancel()
        Keys.onLeftPressed: move(-1)
        Keys.onRightPressed: move(1)
        Keys.onTabPressed: move(1)
        Keys.onBacktabPressed: move(-1)
        Keys.onReturnPressed: go()
        Keys.onEnterPressed: go()

        function go() {
            if (!Session.closingApps) root.run(root.selected);
        }

        function move(step) {
            if (Session.closingApps) return;
            const keys = root.actions.map(a => a.key);
            const i = keys.indexOf(root.selected);
            root.selected = keys[(i + step + keys.length) % keys.length];
            root.countdown = 30;
        }

        // The choices
        ColumnLayout {
            visible: !Session.closingApps
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -20
            spacing: 0

            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 24

                Repeater {
                    model: root.actions

                    Rectangle {
                        id: tile
                        required property var modelData
                        readonly property bool chosen: root.selected === modelData.key
                        width: 168
                        height: 168
                        radius: 36
                        color: chosen ? Theme.alpha(Theme.accent, tileMouse.pressed ? 0.5 : tileMouse.containsMouse ? 0.42 : 0.32)
                                      : Theme.alpha(Theme.bone, tileMouse.pressed ? 0.2 : tileMouse.containsMouse ? 0.14 : 0.08)
                        border.width: 2
                        border.color: chosen ? Theme.accent : Theme.alpha(Theme.bone, 0.1)
                        Behavior on color { ColorAnimation { duration: Theme.shortAnim } }

                        Column {
                            anchors.centerIn: parent
                            spacing: 16

                            LineIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                name: tile.modelData.icon
                                size: 44
                                color: Theme.bone
                            }
                            Words {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: tile.modelData.text
                                font.weight: Font.Medium
                            }
                        }

                        MouseArea {
                            id: tileMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onContainsMouseChanged: if (containsMouse) root.countdown = 30
                            onClicked: root.run(tile.modelData.key)
                        }
                    }
                }
            }

            Words {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 40
                color: root.dimmed
                text: {
                    const n = root.countdown;
                    const s = n === 1 ? " second" : " seconds";
                    if (root.selected === "reboot") return "Restarting in " + n + s;
                    if (root.selected === "shutdown") return "Shutting down in " + n + s;
                    if (root.selected === "suspend") return "Sleeping in " + n + s;
                    return "Logging out in " + n + s;
                }
            }

            BigButton {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 20
                text: "Cancel"
                onClicked: root.cancel()
            }
        }

        // Waiting for apps to close (they may be asking to save)
        ColumnLayout {
            visible: Session.closingApps
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -20
            spacing: 0

            Words {
                Layout.alignment: Qt.AlignHCenter
                text: "Waiting for apps to close…"
                font.pixelSize: 24
                font.weight: Font.Medium
            }
            Words {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 6
                text: "An app may be asking you to save. Cancel to go back to it."
                color: root.dimmed
                font.pixelSize: 16
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 28
                implicitWidth: 480
                implicitHeight: apps.implicitHeight + 16
                radius: 24
                color: Theme.alpha(Theme.bone, 0.08)

                Column {
                    id: apps
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8

                    Repeater {
                        model: Session.remaining.slice(0, 6)

                        Item {
                            id: app
                            required property var modelData
                            readonly property var entry: Tasks.entryOf(modelData)
                            width: apps.width
                            height: 44

                            KIcon {
                                id: appIcon
                                x: 14
                                anchors.verticalCenter: parent.verticalCenter
                                name: app.entry ? app.entry.icon : Tasks.appIdOf(app.modelData)
                                fallback: "application-x-executable"
                                implicitSize: 26
                            }
                            Words {
                                anchors.left: appIcon.right
                                anchors.leftMargin: 14
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                text: Tasks.titleOf(app.modelData) || Tasks.appIdOf(app.modelData)
                                font.pixelSize: 16
                                elide: Text.ElideRight
                            }
                        }
                    }
                    Words {
                        visible: Session.remaining.length > 6
                        x: 54
                        height: 36
                        verticalAlignment: Text.AlignVCenter
                        text: "and " + (Session.remaining.length - 6) + " more"
                        color: root.dimmed
                        font.pixelSize: 16
                    }
                }
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 32
                spacing: 12

                BigButton {
                    text: "Cancel"
                    onClicked: root.cancel()
                }
                BigButton {
                    strong: true
                    text: Session.pending === "reboot" ? "Restart Anyway"
                        : Session.pending === "shutdown" ? "Shut Down Anyway" : "Log Out Anyway"
                    onClicked: Session.finish()
                }
            }
        }
    }

    component Words: Text {
        color: Theme.bone
        font.family: Theme.fontFamily
        font.pixelSize: 19
    }

    component BigButton: Rectangle {
        id: big
        property alias text: label.text
        property bool strong: false
        signal clicked

        implicitWidth: label.implicitWidth + 60
        implicitHeight: 48
        radius: 24
        color: strong ? (bigMouse.pressed ? Theme.accentFillPressed : bigMouse.containsMouse ? Theme.accentFillHover : Theme.accentFill)
                      : Theme.alpha(Theme.bone, bigMouse.pressed ? 0.24 : bigMouse.containsMouse ? 0.18 : 0.12)
        Behavior on color { ColorAnimation { duration: Theme.shortAnim } }

        Words {
            id: label
            anchors.centerIn: parent
            color: big.strong ? Theme.accentText : Theme.bone
            font.pixelSize: 17
            font.weight: Font.Medium
        }
        MouseArea {
            id: bigMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: big.clicked()
        }
    }
}
