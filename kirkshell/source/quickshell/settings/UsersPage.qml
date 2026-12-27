import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.services

// The people who use this computer (services/Accounts.qml): your name,
// picture and password, logging in automatically, the other accounts, and
// adding one.
SettingsPage {
    id: page

    title: "Users"
    description: "The people who use this computer: names, pictures, passwords, and who may change the computer's settings."

    readonly property var me: Accounts.me
    readonly property var others: Accounts.users.filter(u => !u.me)
    // The account whose password is being changed, or being removed (login)
    property string passwordFor: ""
    property string removing: ""
    property bool adding: false
    property string message: ""
    // Your password was changed (a word about KDE Wallet follows)
    property bool changedMine: false

    onShown: {
        Accounts.load();
        message = "";
    }
    onVisibleChanged: if (!visible) {
        passwordFor = "";
        removing = "";
    }

    function kindOf(u) {
        return u.admin ? "Administrator" : "Standard";
    }
    function nameOf(u) {
        return u ? (u.name !== "" ? u.name : u.login) : "";
    }
    // (names go in the account's list of details, which : and , divide)
    function goodName(text) {
        return text.trim() !== "" && !/[:,\n]/.test(text);
    }

    Connections {
        target: Accounts
        function onUsersChanged() {
            if (!nameField.input.activeFocus) nameField.text = page.me ? page.me.name : "";
        }
        function onDoneChanged() {
            if (Accounts.done === "add") page.clearNew();
            if (Accounts.done === "remove") page.removing = "";
        }
    }

    // A round picture of someone, or the first letter of their name (inline
    // components can't see the page's ids: what they need is given to them)
    component Avatar: Item {
        id: av

        property var user: null
        property int size: 48
        readonly property bool hasPicture: img.status === Image.Ready

        implicitWidth: size
        implicitHeight: size

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Theme.accentFill

            KText {
                anchors.centerIn: parent
                text: (av.user ? (av.user.name !== "" ? av.user.name : av.user.login) : "").charAt(0).toUpperCase()
                color: Theme.accentText
                font.pointSize: Math.max(Theme.fontSize, Math.round(av.size / 3))
                font.weight: Font.Bold
            }
        }

        ClippingRectangle {
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            visible: av.hasPicture

            Image {
                id: img
                anchors.fill: parent
                source: av.user && av.user.picture !== "" ? "file://" + av.user.picture + "?v=" + Accounts.version : ""
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(av.size * 2, av.size * 2)
                asynchronous: true
                cache: false
            }
        }
    }

    // Two boxes for a new password, and the button that sets it
    component PasswordForm: ColumnLayout {
        id: pf

        property var user: null
        // the password went off to be set; the form is done (either way)
        signal sent()
        signal finished()

        function clear() {
            first.text = "";
            again.text = "";
        }

        spacing: 8

        KTextField {
            id: first
            implicitWidth: 260
            password: true
            placeholder: "New password"
            onAccepted: again.forceFocus()
        }
        KTextField {
            id: again
            implicitWidth: 260
            password: true
            placeholder: "The new password again"
            // (not while the rest is still to come)
            invalid: text !== "" && text !== first.text && !(input.activeFocus && first.text.startsWith(text))
            onAccepted: change.clicked()
        }
        Note {
            visible: again.invalid
            text: "The two passwords are not the same."
            color: Theme.negative
        }
        RowLayout {
            spacing: 8

            KButton {
                id: change
                text: "Change Password"
                primary: true
                enabled: first.text !== "" && first.text === again.text && !Accounts.busy
                onClicked: {
                    if (!enabled) return;
                    Accounts.setPassword(pf.user, first.text);
                    pf.sent();
                    pf.clear();
                    pf.finished();
                }
            }
            KButton {
                text: "Cancel"
                onClicked: {
                    pf.clear();
                    pf.finished();
                }
            }
        }
    }

    Note {
        Layout.leftMargin: 4
        visible: !Accounts.available
        color: Theme.negative
        font.pointSize: Theme.fontSize
        text: "The accounts service is not running (accounts-daemon). Run kirkshell update in Konsole, then try again."
    }

    // ---- You
    RowLayout {
        visible: page.me !== null
        spacing: 16

        Avatar {
            id: myAvatar
            user: page.me
            size: 72

            // The picture chosen, cut to a square (off the page, but drawn,
            // to be saved as a picture for AccountsService)
            Item {
                id: cropper

                property string dest: ""

                x: -10000
                width: 256
                height: 256

                Image {
                    id: cropImage
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    smooth: true
                    mipmap: true
                    onStatusChanged: {
                        if (status === Image.Ready && cropper.dest !== "") cropper.save();
                        else if (status === Image.Error) {
                            page.message = "That picture could not be opened.";
                            cropper.dest = "";
                        }
                    }
                }

                function use(file, dest) {
                    cropper.dest = dest;
                    cropImage.source = "";
                    cropImage.source = "file://" + file;
                }

                function save() {
                    const dest = cropper.dest;
                    cropper.dest = "";
                    cropper.grabToImage(result => {
                        if (result.saveToFile(dest)) Accounts.setPicture(page.me, dest);
                        else page.message = "That picture could not be used.";
                        cropImage.source = "";
                    }, Qt.size(256, 256));
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            KText {
                Layout.fillWidth: true
                text: page.nameOf(page.me)
                font.pointSize: Theme.fontSize + 4
                font.weight: Font.DemiBold
            }
            KText {
                Layout.fillWidth: true
                text: page.me ? page.me.login + "  ·  " + page.kindOf(page.me) : ""
                color: Theme.textMuted
            }
        }
    }

    Card {
        visible: page.me !== null

        SettingRow {
            title: "Name"

            KTextField {
                id: nameField
                implicitWidth: 240
                placeholder: "Your full name"
                invalid: text !== "" && !page.goodName(text)
                onAccepted: saveName.clicked()
            }
            KButton {
                id: saveName
                text: "Save"
                visible: page.me !== null && nameField.text.trim() !== page.me.name
                enabled: page.goodName(nameField.text) && !Accounts.busy
                onClicked: if (enabled) Accounts.setName(page.me, nameField.text.trim())
            }
        }

        SettingRow {
            title: "Picture"
            note: "Shown on the lock and login screens and in the launcher."

            KButton {
                text: "Remove"
                visible: myAvatar.hasPicture
                enabled: !Accounts.busy
                onClicked: Accounts.setPicture(page.me, "")
            }
            KButton {
                text: "Choose…"
                enabled: !Accounts.busy && !chooser.running
                onClicked: {
                    page.message = "";
                    chooser.running = true;
                }
            }
        }

        SettingRow {
            id: myPassword
            readonly property bool changing: page.me !== null && page.passwordFor === page.me.login
            title: "Password"
            note: page.passwordFor === "" && page.changedMine && Accounts.done === "password"
                  ? "Your password is changed. Passwords that apps saved (KDE Wallet) still open with your old one: change that one in KDE Wallet Manager." : ""

            KButton {
                visible: !myPassword.changing
                text: "Change…"
                onClicked: {
                    page.passwordFor = page.me.login;
                    page.changedMine = false;
                }
            }
            PasswordForm {
                visible: myPassword.changing
                Layout.topMargin: 6
                Layout.bottomMargin: 6
                user: page.me
                onSent: page.changedMine = true
                onFinished: page.passwordFor = ""
            }
        }

        SwitchRow {
            visible: Accounts.sddm
            enabled: !Accounts.busy
            title: "Log in automatically when the computer starts"
            checked: page.me !== null && Accounts.autoLogin === page.me.login
            note: checked ? "Anyone who turns the computer on can use your account. The lock screen still asks for your password."
                : Accounts.autoLogin !== "" ? "Now " + Accounts.autoLogin + " is logged in automatically."
                : ""
            onToggled: c => Accounts.setAutoLogin(c)
        }

        SettingRow {
            visible: page.message !== "" || Accounts.error !== ""
            note: page.message !== "" ? page.message : Accounts.error
            noteColor: Theme.negative
        }
    }

    // ---- Everyone else
    Section {
        visible: Accounts.loaded && Accounts.available
        title: "Other accounts"
        note: page.others.length === 0 ? "No one else has an account on this computer."
            : "Changing someone else's account asks for an administrator's password. Administrators may change the computer's settings; standard accounts may not."

        ListBox {
            id: list
            visible: page.others.length > 0

            Repeater {
                model: page.others

                Item {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool changingPassword: page.passwordFor === modelData.login
                    readonly property bool asking: page.removing === modelData.login
                    // (the computer keeps at least one administrator)
                    readonly property bool lastAdmin: modelData.admin && Accounts.admins <= 1

                    width: list.rowWidth
                    height: col.implicitHeight + 16

                    RowLine { first: row.index === 0 }

                    ColumnLayout {
                        id: col
                        x: 10
                        y: 8
                        width: parent.width - 18
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Avatar {
                                user: row.modelData
                                size: 36
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                KText {
                                    Layout.fillWidth: true
                                    text: page.nameOf(row.modelData)
                                }
                                KText {
                                    Layout.fillWidth: true
                                    text: row.modelData.login + "  ·  " + page.kindOf(row.modelData)
                                    color: Theme.textMuted
                                    font.pointSize: Theme.smallFontSize
                                }
                            }

                            KButton {
                                text: "Password…"
                                enabled: !Accounts.busy
                                onClicked: {
                                    page.removing = "";
                                    page.passwordFor = row.changingPassword ? "" : row.modelData.login;
                                }
                            }
                            KButton {
                                text: row.modelData.admin ? "Make Standard" : "Make Administrator"
                                enabled: !Accounts.busy && !row.lastAdmin
                                onClicked: Accounts.setAdmin(row.modelData, !row.modelData.admin)
                            }
                            KButton {
                                text: "Remove…"
                                enabled: !Accounts.busy
                                onClicked: {
                                    page.passwordFor = "";
                                    page.removing = row.asking ? "" : row.modelData.login;
                                }
                            }
                        }

                        PasswordForm {
                            visible: row.changingPassword
                            Layout.leftMargin: 46
                            user: row.modelData
                            onSent: page.changedMine = false
                            onFinished: page.passwordFor = ""
                        }

                        ColumnLayout {
                            visible: row.asking
                            Layout.leftMargin: 46
                            spacing: 8

                            KText {
                                Layout.fillWidth: true
                                text: "Remove " + page.nameOf(row.modelData) + "'s account? Their files can be kept (in /home/" + row.modelData.login + ") or deleted."
                                wrapMode: Text.WordWrap
                                elide: Text.ElideNone
                            }
                            RowLayout {
                                spacing: 8

                                KButton {
                                    text: "Remove, Keep Files"
                                    onClicked: Accounts.removeUser(row.modelData, false)
                                }
                                KButton {
                                    text: "Remove and Delete Files"
                                    onClicked: Accounts.removeUser(row.modelData, true)
                                }
                                KButton {
                                    text: "Cancel"
                                    onClicked: page.removing = ""
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- Adding an account
    property bool loginEdited: false

    function clearNew() {
        adding = false;
        loginEdited = false;
        newName.text = "";
        newLogin.text = "";
        newPassword.text = "";
        newAgain.text = "";
        newKind.value = "standard";
    }

    readonly property bool newReady: Accounts.validLogin(newLogin.text) && newPassword.text !== ""
        && newPassword.text === newAgain.text && (newName.text === "" || goodName(newName.text))

    Section {
        visible: Accounts.loaded && Accounts.available
        title: "Add an account"
        note: "For someone else who uses this computer, so they have their own files and settings. Adding an account asks for an administrator's password."

        KButton {
            visible: !page.adding
            text: "Add Account…"
            icon: "user-plus"
            onClicked: page.adding = true
        }

        Card {
            visible: page.adding

            SettingRow {
                title: "Full name"

                KTextField {
                    id: newName
                    implicitWidth: 260
                    placeholder: "Their name"
                    invalid: text !== "" && !page.goodName(text)
                    onTextChanged: if (!page.loginEdited) newLogin.text = Accounts.loginFrom(text)
                }
            }

            SettingRow {
                title: "User name"
                note: Accounts.users.some(u => u.login === newLogin.text) ? "There is an account called " + newLogin.text + " already."
                    : "Small letters (a to z), digits, - and _, starting with a letter."
                noteColor: newLogin.invalid ? Theme.negative : Theme.textMuted

                KTextField {
                    id: newLogin
                    implicitWidth: 260
                    placeholder: "For logging in"
                    invalid: text !== "" && !Accounts.validLogin(text)
                }
                Connections {
                    target: newLogin.input
                    function onTextEdited() {
                        page.loginEdited = true;
                    }
                }
            }

            SettingRow {
                title: "Password"

                KTextField {
                    id: newPassword
                    implicitWidth: 260
                    password: true
                    onAccepted: newAgain.forceFocus()
                }
            }

            SettingRow {
                title: "Password again"
                note: newAgain.invalid ? "The two passwords are not the same." : ""
                noteColor: Theme.negative

                KTextField {
                    id: newAgain
                    implicitWidth: 260
                    password: true
                    invalid: text !== "" && text !== newPassword.text && !(input.activeFocus && newPassword.text.startsWith(text))
                    onAccepted: addButton.clicked()
                }
            }

            ChoiceRow {
                id: newKind
                title: "Kind"
                note: value === "admin" ? "May change the computer's settings." : "Can't change the computer's settings."
                popupLayer: page.popupLayer
                value: "standard"
                options: [
                    { text: "Standard", value: "standard" },
                    { text: "Administrator", value: "admin" }
                ]
                onActivated: v => newKind.value = v
            }

            SettingRow {
                KButton {
                    text: "Cancel"
                    onClicked: page.clearNew()
                }
                KButton {
                    id: addButton
                    text: "Add Account"
                    primary: true
                    enabled: page.newReady && !Accounts.busy
                    onClicked: {
                        if (!enabled) return;
                        Accounts.addUser(newLogin.text, newName.text.trim(), newKind.value === "admin", newPassword.text);
                        newPassword.text = "";
                        newAgain.text = "";
                    }
                }
            }
        }
    }

    // A file chooser in its own window: KDE's if kdialog is installed. The
    // picture is cut to a square in the folder it prints first.
    Process {
        id: chooser

        command: ["sh", "-c",
            'dir="${XDG_CACHE_HOME:-$HOME/.cache}/kirkshell"; mkdir -p "$dir" || exit 1; echo "$dir"; ' +
            'pics=$(xdg-user-dir PICTURES 2>/dev/null); [ -d "$pics" ] || pics=$HOME; ' +
            'if command -v kdialog >/dev/null 2>&1; then ' +
            'exec kdialog --title "Choose your picture" --getopenfilename "$pics" "image/png image/jpeg image/webp image/avif image/bmp image/gif"; ' +
            'elif command -v zenity >/dev/null 2>&1; then ' +
            'exec zenity --file-selection --title="Choose your picture" --filename="$pics/" --file-filter="Pictures | *.png *.jpg *.jpeg *.webp *.avif *.bmp *.gif"; ' +
            'else exit 127; fi']
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l !== "");
                if (lines.length >= 2) cropper.use(lines[1], lines[0] + "/face.png");
            }
        }
        onExited: code => {
            if (code === 127) page.message = "Choosing a picture needs kdialog (sudo pacman -S kdialog).";
        }
    }
}
