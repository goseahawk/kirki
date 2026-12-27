import QtCore
import QtQml
import QtQuick
import "signin.js" as Look

// Kirkshell's login screen, a theme for SDDM: the lock screen's look
// (SignIn.qml), with the accounts and desktops to pick from. SDDM runs it as
// its own user, once for each monitor.
//
// The monitors all show the same, and any of them can be typed on: the keys go
// to one of them, which may be a laptop's own with its lid closed. What they
// share is in `config`, SDDM's one copy of theme.conf for all of them.
Rectangle {
    id: root

    color: Theme.ink

    property date now: new Date()
    property var accounts: []
    property var sessions: []
    readonly property int chosen: Number(config.account) || 0
    readonly property var account: accounts[chosen] || null
    readonly property int session: Number(config.session) || 0
    // Typing an account's name instead of picking one
    readonly property bool asking: config.asking === true || (ready && accounts.length === 0)
    property bool ready: false
    // How wide another account's button gets with a long name
    readonly property int widestPill: 200
    // Opened from Kirkshell Settings to have a look, by one of the accounts
    // and not as SDDM's own, with no SDDM behind it
    property bool preview: false

    // How large it all is on this monitor: as in Kirkshell, if it was used
    // there, or else by how fine its picture is, as Hyprland does; but no
    // larger than fits
    readonly property real zoom: {
        const own = account ? account.scaleOf(Screen.name) / Screen.devicePixelRatio : 0;
        const dpi = Screen.pixelDensity * 25.4;
        const usual = dpi > 500 ? 1 : dpi > 200 ? 2 : dpi > 140 ? 1.5 : 1;
        return Math.max(0.5, Math.min(own > 0 ? own : usual, width / 1000, height / 700));
    }

    function pick(index) {
        config.asking = index < 0;
        if (index >= 0) config.account = index;
        config.password = "";
        config.error = "";
        config.hint = "";
        config.sure = false;
        signIn.focusPassword();
    }

    function submit() {
        if (config.busy === true) return;
        const who = asking ? String(config.typedName).trim() : account.login;
        config.error = "";
        config.message = "";
        if (who === "") {
            config.hint = "Type your user name first";
            return;
        }
        // An account can have no password, but Enter may only have been
        // pressed to wake the screen
        if (config.password === "" && config.sure !== true) {
            config.sure = true;
            config.hint = "Press Enter again if there is no password";
            return;
        }
        config.hint = "";
        config.sure = false;
        // (there is no answer in a preview)
        config.busy = !preview;
        sddm.login(who, config.password, session);
    }

    Component.onCompleted: {
        const found = [];
        for (let i = 0; i < people.count; i++) found.push(people.itemAt(i));
        accounts = found;
        const desktops = [];
        for (let i = 0; i < kinds.count; i++) desktops.push(kinds.objectAt(i));
        sessions = desktops;
        // (SDDM tells only itself who was here last, and in which desktop: a
        // preview shows who is looking, and Kirkshell)
        const home = String(StandardPaths.writableLocation(StandardPaths.HomeLocation));
        const viewer = found.findIndex(a => "file://" + a.homeDir === home);
        preview = viewer >= 0;
        // (the first monitor's sets what they share)
        if (config.account === "") config.account = Math.max(0, preview ? viewer : userModel.lastIndex);
        if (config.session === "") config.session =
            Math.max(0, preview ? desktops.findIndex(d => d.name.startsWith("Kirkshell")) : sessionModel.lastIndex);
        ready = true;
    }

    Connections {
        target: sddm
        // (each monitor hears these)
        function onLoginFailed() {
            config.busy = false;
            config.password = "";
            config.error = config.message !== "" ? config.message : "Incorrect password";
            signIn.shake();
        }
        // What the system says about it (that the account is locked, or to
        // touch the fingerprint reader)
        function onInformationMessage(message) {
            config.message = message.trim();
        }
    }

    // Qt's on-screen keyboard, where SDDM is set to use it, opens by itself
    // and covers the password box. Here it waits for its button. (Under
    // Wayland it isn't Qt's.)
    Connections {
        target: Qt.inputMethod
        enabled: Qt.platform.pluginName === "xcb"
        function onVisibleChanged() {
            if (!Qt.inputMethod.visible) {
                keysClosed.restart();
                return;
            }
            config.screenKeys = true;
            if (config.screenKeysOpen !== true) Qt.inputMethod.hide();
        }
    }
    // (it also closes, and opens again, when typing goes to another monitor)
    Timer {
        id: keysClosed
        interval: 300
        onTriggered: if (!Qt.inputMethod.visible) config.screenKeysOpen = false
    }
    Window.onActiveChanged: if (Window.active && config.screenKeysOpen === true) Qt.inputMethod.show()
    function toggleKeys() {
        const open = config.screenKeysOpen !== true;
        config.screenKeysOpen = open;
        signIn.focusPassword();
        if (open) Qt.inputMethod.show();
        else Qt.inputMethod.hide();
    }

    // (SDDM always answers; if it doesn't, this isn't stuck)
    Timer {
        interval: 60000
        running: config.busy === true
        onTriggered: {
            config.busy = false;
            config.error = "No answer. Try again.";
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            const now = new Date();
            if (now.getMinutes() !== root.now.getMinutes()) root.now = now;
        }
    }

    // (or by someone else: SDDM tells its own the computer's name first)
    Timer {
        interval: 3000
        running: true
        onTriggered: root.preview = sddm.hostName === ""
    }
    Connections {
        target: sddm
        function onHostNameChanged() { root.preview = false; }
    }
    readonly property bool closing: config.closing === true
    onClosingChanged: if (closing) Window.window.close()

    Binding { target: Theme; property: "accent"; value: root.account ? root.account.accent : "#9b6ef3" }
    Binding { target: Theme; property: "accentText"; value: root.account ? root.account.accentText : "#ffffff" }
    Binding {
        target: Theme
        property: "fontFamily"
        value: root.account && Qt.fontFamilies().includes(root.account.font) ? root.account.font : "Google Sans"
    }

    Instantiator {
        id: kinds
        model: sessionModel
        QtObject {
            required property string name
        }
    }

    // The accounts, each with its wallpaper
    Repeater {
        id: people
        model: userModel
        Account {
            opacity: index === root.chosen && status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 300 } }
        }
    }

    Item {
        id: content
        width: root.width / root.zoom
        height: root.height / root.zoom
        scale: root.zoom
        transformOrigin: Item.TopLeft
        opacity: root.ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 250 } }

        SignIn {
            id: signIn
            anchors.fill: parent
            zoom: root.zoom
            covered: config.screenKeysOpen === true && root.Window.active ? Qt.inputMethod.keyboardRectangle.height / root.zoom : 0

            now: root.now
            timeFormat: root.account ? root.account.timeFormat : Qt.locale().timeFormat(Locale.ShortFormat)
            dateText: root.account ? root.account.dateText(root.now)
                : Qt.locale().toString(root.now, Look.dateFormat("dddd, MMMM d", Qt.locale().dateFormat(Locale.ShortFormat)))
            name: root.account ? root.account.title : ""
            nameBox: root.asking ? nameBox : null
            picture: root.account && !root.asking ? root.account.picture : ""
            emblem: config.bird ? bird : person

            password: config.password
            busy: config.busy === true
            error: config.error
            hint: config.busy === true && config.message !== "" ? config.message
                : config.hint !== "" ? config.hint
                : keyboard.capsLock ? "Caps Lock is on"
                : root.preview ? "This is how it looks. Press Esc to close it." : ""
            onEdited: text => {
                config.password = text;
                config.error = "";
                config.hint = "";
                config.sure = false;
            }
            onSubmitted: root.submit()

            powerButtons: [
                { key: "sleep", icon: "moon", text: "Sleep", can: sddm.canSuspend },
                { key: "restart", icon: "rotate-cw", text: "Restart", again: "Click again to restart", can: sddm.canReboot },
                { key: "shutdown", icon: "power", text: "Shut Down", again: "Click again to shut down", can: sddm.canPowerOff }
            ].filter(b => b.can || root.preview)
            onPowerPressed: key => {
                if (root.preview) return;
                if (key === "sleep") sddm.suspend();
                else if (key === "restart") sddm.reboot();
                else sddm.powerOff();
            }

            // The desktop to log in to
            SignIn.Pill {
                visible: root.sessions.length > 1
                width: desktop.implicitWidth + 28
                color: Theme.alpha(Theme.bone, desktopPress.containsMouse || menu.open ? 0.16 : 0.08)

                Row {
                    id: desktop
                    anchors.centerIn: parent
                    spacing: 7

                    SignIn.Words {
                        width: Math.min(implicitWidth, 190)
                        elide: Text.ElideRight
                        text: root.sessions[root.session] ? root.sessions[root.session].name : "Desktop"
                    }
                    LineIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "chevron-up"
                        size: 16
                        color: signIn.dimmed
                    }
                }
                SignIn.Press {
                    id: desktopPress
                    onAct: menu.open = !menu.open
                }
            }

            // The keyboard layout (click for the next one)
            SignIn.Pill {
                visible: keyboard.layouts.length > 1
                width: layout.implicitWidth + 28

                SignIn.Words {
                    id: layout
                    anchors.centerIn: parent
                    text: keyboard.layouts[keyboard.currentLayout] ? keyboard.layouts[keyboard.currentLayout].shortName : ""
                }
                SignIn.Press {
                    onAct: keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length
                }
            }

            SignIn.Pill {
                visible: config.screenKeys === true
                width: 48

                LineIcon {
                    anchors.centerIn: parent
                    name: "keyboard"
                    size: 22
                    color: signIn.dimmed
                }
                SignIn.Press { onAct: root.toggleKeys() }
            }
        }

        // The other accounts, as many as there is room for
        Row {
            id: others

            readonly property var list: root.accounts.filter((a, i) => root.asking || i !== root.chosen)
            readonly property int room: Math.max(1, Math.floor((signIn.middle + spacing) / (root.widestPill + spacing)))
            readonly property bool more: root.accounts.length > 0 && (list.length > room || !userModel.containsAllUsers)

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            // (in line with the buttons at the right)
            anchors.bottomMargin: signIn.margin + 4
            spacing: 10

            Repeater {
                model: others.list.slice(0, others.more ? Math.max(1, others.room - 1) : others.room)

                AccountPill {
                    required property var modelData
                    text: modelData.title
                    picture: modelData.picture
                    onAct: root.pick(modelData.index)
                }
            }
            AccountPill {
                visible: others.more && !root.asking
                text: "Another Account"
                onAct: root.pick(-1)
            }
        }

        MouseArea {
            anchors.fill: parent
            visible: menu.open
            onClicked: menu.open = false
        }

        // The desktops to pick from
        Rectangle {
            id: menu

            property bool open: false
            onOpenChanged: {
                list.currentIndex = root.session;
                if (open) list.forceActiveFocus();
                else signIn.focusPassword();
            }

            x: signIn.margin
            y: parent.height - signIn.margin - 44 - 10 - height
            width: 290
            height: list.height + 12
            radius: 18
            color: Theme.alpha(Theme.ink, 0.94)
            border.width: 1
            border.color: Theme.alpha(Theme.bone, 0.14)
            visible: opacity > 0
            opacity: open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }

            ListView {
                id: list
                x: 6
                y: 6
                width: parent.width - 12
                height: Math.min(contentHeight, 40 * 7.5)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: true
                highlightMoveDuration: 0
                model: root.sessions

                function choose() {
                    config.session = currentIndex;
                    menu.open = false;
                }
                Keys.onReturnPressed: choose()
                Keys.onEnterPressed: choose()
                Keys.onSpacePressed: choose()
                Keys.onEscapePressed: menu.open = false
                Keys.onTabPressed: menu.open = false

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    width: list.width
                    height: 40
                    radius: 12
                    color: Theme.alpha(Theme.bone, ListView.isCurrentItem ? 0.12 : 0)

                    SignIn.Words {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.right: check.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.name
                        color: Theme.bone
                        elide: Text.ElideRight
                    }
                    LineIcon {
                        id: check
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        name: "check"
                        size: 18
                        visible: row.index === root.session
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onPositionChanged: list.currentIndex = row.index
                        onClicked: {
                            list.currentIndex = row.index;
                            list.choose();
                        }
                    }
                }
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.preview
        onActivated: config.closing = true
    }

    // The Kirkus bird, or a person where its picture isn't there
    Component {
        id: bird
        Image {
            width: 64
            height: 64
            sourceSize: Qt.size(64 * root.zoom * Screen.devicePixelRatio, 64 * root.zoom * Screen.devicePixelRatio)
            source: Look.bird(config.bird, Theme.bone, Theme.accent)
        }
    }
    Component {
        id: person
        LineIcon {
            name: "user"
            size: 48
        }
    }

    Component {
        id: nameBox
        SignIn.Box {
            lit: entry.activeFocus

            SignIn.Entry {
                id: entry
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                anchors.verticalCenter: parent.verticalCenter
                enabled: config.busy !== true
                placeholder: "User name"
                text: config.typedName
                onTextChanged: if (text !== config.typedName) config.typedName = text
                onAccepted: signIn.focusPassword()
                Component.onCompleted: forceActiveFocus()
            }
        }
    }

    component AccountPill: Rectangle {
        id: pill

        property alias text: words.text
        property alias picture: face.source
        signal act

        width: words.x + words.width + 16
        height: 44
        radius: 22
        color: Theme.alpha(Theme.bone, press.pressed ? 0.24 : press.containsMouse ? 0.17 : 0.1)

        SignIn.Face {
            id: face
            x: 6
            y: 6
            width: 32
            height: 32
            zoom: root.zoom
        }
        LineIcon {
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            visible: !face.visible
            name: "user"
            size: 20
        }
        SignIn.Words {
            id: words
            x: 46
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.widestPill - x - 16)
            elide: Text.ElideRight
            color: Theme.bone
        }
        SignIn.Press {
            id: press
            onAct: pill.act()
        }
    }
}
