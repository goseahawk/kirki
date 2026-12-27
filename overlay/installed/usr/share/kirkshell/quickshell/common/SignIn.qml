import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import "signin.js" as Look

// How the lock screen (quickshell/lock) and the login screen (share/sddm)
// look: a big, light clock, and your picture (or the Kirkus bird) and name
// over a round password box. Light words on a dark picture, in light mode
// too. What is behind it, and what happens with a password, is up to them.
//
// The login screen has copies of this file, LineIcon.qml and lineicons.js, and
// a small Theme of its own, so they use nothing else of the shell.
Item {
    id: root

    property date now: new Date()
    // (one of Qt's formats)
    property string timeFormat: "HH:mm"
    property string dateText: ""

    property string name: ""
    // Your picture, and what is shown without one
    property url picture: ""
    property Component emblem: null
    // In place of the name (the login screen can ask for it)
    property Component nameBox: null

    property string password: ""
    property string placeholder: "Password"
    // (while it is looked at)
    property bool busy: false
    // Under the box: what went wrong, or else a hint
    property string error: ""
    property string hint: ""

    // How much it is magnified (on the login screen), for sharp pictures
    property real zoom: 1
    // How much of it an on-screen keyboard covers, from the bottom
    property real covered: 0

    // The buttons at the bottom right: [{ key, icon, text, again }]. One with
    // `again` asks for a second click with it.
    property var powerButtons: []
    // What is at the bottom left (Pills)
    default property alias corner: cornerRow.data

    signal edited(string text)
    signal submitted
    signal powerPressed(string key)
    signal capsLockPressed

    readonly property color dimmed: "#d9d4cb"
    readonly property color errorColor: "#ff8a80"
    readonly property int clockSize: Math.max(96, Math.min(200, Math.round(height * 0.15)))
    // (for the login screen: a font from a file has its other weights only
    // like this)
    readonly property var medium: ({ "wght": 500 })
    readonly property int margin: 40
    // The room between what is at the bottom left and right, in the middle
    readonly property int middle: width - 2 * (margin + Math.max(cornerRow.width, power.width) + 24)

    function focusPassword() {
        input.forceActiveFocus();
    }

    // For a wrong password
    function shake() {
        shakeAnim.restart();
    }

    // Typing goes to the password box, wherever Tab has come to
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            input.forceActiveFocus();
        } else if (event.text !== "" && event.text >= " " && event.text !== "\u007f"
                   && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            input.forceActiveFocus();
            input.insert(input.length, event.text);
        } else {
            return;
        }
        event.accepted = true;
    }

    MouseArea {
        anchors.fill: parent
        onClicked: input.forceActiveFocus()
    }

    // The time and date
    Column {
        id: top
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.145)
        spacing: 4
        visible: root.covered === 0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            height: root.clockSize
            verticalAlignment: Text.AlignVCenter
            text: Look.bigClock(root.now, root.timeFormat)
            textFormat: Text.PlainText
            color: Theme.bone
            font.family: Theme.brandFont
            font.pixelSize: root.clockSize
            font.weight: Font.Light
            // (the font's shapes for big sizes)
            font.variableAxes: ({ "opsz": 40, "wght": 300 })
            font.letterSpacing: -root.clockSize * 0.022
            // (Qt draws letters this big with corners on their curves otherwise)
            renderType: Text.CurveRendering
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.dateText
            textFormat: Text.PlainText
            color: root.dimmed
            font.family: Theme.brandFont
            font.pixelSize: Math.min(34, Math.round(root.clockSize * 0.19))
        }
    }

    // (higher on a small screen, to stay clear of what is at the bottom)
    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.covered > 0 ? Math.round((parent.height - root.covered - height) / 2)
            : Math.max(top.y + top.height + 32,
                       Math.min(Math.round(parent.height * 0.52), parent.height - root.margin - power.height - 20 - height))
        spacing: 14

        // Your picture, or the bird
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 96
            implicitHeight: 96
            radius: 48
            color: Theme.alpha(Theme.bone, 0.1)
            border.width: 1
            border.color: Theme.alpha(Theme.bone, 0.12)

            Loader {
                anchors.centerIn: parent
                visible: !face.visible
                sourceComponent: root.emblem
            }

            Face {
                id: face
                anchors.fill: parent
                anchors.margins: 1
                source: root.picture
                zoom: root.zoom
            }
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: 480
            visible: !root.nameBox
            text: root.name
            textFormat: Text.PlainText
            color: Theme.bone
            font.family: Theme.fontFamily
            font.pixelSize: 24
            font.weight: Font.Medium
            font.variableAxes: root.medium
            elide: Text.ElideRight
        }
        Loader {
            Layout.alignment: Qt.AlignHCenter
            visible: !!root.nameBox
            sourceComponent: root.nameBox
        }

        // Password box with the round arrow button
        Box {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 6
            lit: input.activeFocus
            wrong: root.error !== ""

            transform: Translate { id: shift }

            SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: shift; property: "x"; to: -10; duration: 50 }
                NumberAnimation { target: shift; property: "x"; to: 10; duration: 70 }
                NumberAnimation { target: shift; property: "x"; to: -6; duration: 60 }
                NumberAnimation { target: shift; property: "x"; to: 4; duration: 50 }
                NumberAnimation { target: shift; property: "x"; to: 0; duration: 40 }
            }

            Entry {
                id: input
                anchors.left: parent.left
                anchors.right: go.left
                anchors.leftMargin: 22
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                focus: true
                activeFocusOnTab: true
                echoMode: TextInput.Password
                passwordCharacter: "•"
                enabled: !root.busy
                placeholder: root.placeholder
                text: root.password
                onTextChanged: if (text !== root.password) root.edited(text)
                onAccepted: root.submitted()
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_CapsLock) capsLater.restart();
                    if (event.key === Qt.Key_Escape) root.edited("");
                }
            }

            Timer {
                id: capsLater
                interval: 80
                onTriggered: root.capsLockPressed()
            }

            Rectangle {
                id: go
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                height: 40
                radius: 20
                color: goMouse.pressed ? Theme.accentFillPressed : goMouse.containsMouse ? Theme.accentFillHover : Theme.accentFill
                opacity: root.busy ? 0.6 : 1

                LineIcon {
                    anchors.centerIn: parent
                    name: "arrow-right"
                    size: 20
                    thickness: 2
                    color: Theme.accentText
                }

                MouseArea {
                    id: goMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.submitted()
                }
            }
        }

        // Messages under the box
        Message {
            Layout.alignment: Qt.AlignHCenter
            opacity: text !== "" ? 1 : 0
            text: root.error !== "" ? root.error : root.hint
            textColor: root.error !== "" ? root.errorColor : root.dimmed
        }
    }

    Row {
        id: cornerRow
        anchors.left: parent.left
        anchors.leftMargin: root.margin
        anchors.verticalCenter: power.verticalCenter
        spacing: 10
    }

    // Sleep, restart and shut down
    Row {
        id: power
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: root.margin
        height: 52
        spacing: 12

        property string asked: ""

        Timer {
            id: askedTimer
            interval: 4000
            onTriggered: power.asked = ""
        }

        Repeater {
            model: root.powerButtons

            Rectangle {
                id: button
                required property var modelData
                readonly property bool asked: power.asked === modelData.key
                width: 52
                height: 52
                radius: 26
                color: asked ? Theme.accentFill : Theme.alpha(Theme.bone, press.pressed ? 0.24 : press.containsMouse ? 0.17 : 0.1)
                Behavior on color { ColorAnimation { duration: 120 } }

                LineIcon {
                    anchors.centerIn: parent
                    name: button.modelData.icon
                    size: 22
                    color: button.asked ? Theme.accentText : Theme.bone
                }
                Press {
                    id: press
                    onAct: {
                        if (button.modelData.again && !button.asked) {
                            power.asked = button.modelData.key;
                            askedTimer.restart();
                            return;
                        }
                        power.asked = "";
                        root.powerPressed(button.modelData.key);
                    }
                }
                // (its right end stays on the screen)
                Message {
                    anchors.bottom: parent.top
                    anchors.bottomMargin: 10
                    x: Math.min((parent.width - width) / 2, power.width - button.x - width)
                    visible: button.asked || ((press.containsMouse || press.activeFocus) && power.asked === "")
                    text: button.asked ? button.modelData.again : button.modelData.text
                }
            }
        }
    }

    component Words: Text {
        textFormat: Text.PlainText
        color: "#d9d4cb"
        font.family: Theme.fontFamily
        font.pixelSize: 16
        font.weight: Font.Medium
        font.variableAxes: ({ "wght": 500 })
    }

    component Pill: Rectangle {
        height: 36
        radius: 18
        color: Theme.alpha(Theme.bone, 0.08)
    }

    // Words on a dark pill, to be read on any picture
    component Message: Rectangle {
        property alias text: words.text
        property alias textColor: words.color
        implicitWidth: words.implicitWidth + 28
        implicitHeight: 32
        radius: 16
        color: Theme.alpha(Theme.ink, 0.6)

        Text {
            id: words
            anchors.centerIn: parent
            textFormat: Text.PlainText
            color: Theme.bone
            font.family: Theme.fontFamily
            font.pixelSize: 15
        }
    }

    // A round box to type in
    component Box: Rectangle {
        property bool lit: false
        property bool wrong: false
        implicitWidth: 360
        implicitHeight: 52
        radius: 26
        color: Theme.alpha(Theme.bone, 0.1)
        border.width: 1
        border.color: wrong ? "#ff8a80" : Theme.alpha(Theme.bone, lit ? 0.26 : 0.14)
        Behavior on border.color { ColorAnimation { duration: 150 } }
    }

    component Entry: TextInput {
        id: entry
        property alias placeholder: words.text
        color: Theme.bone
        selectionColor: Theme.accentFill
        selectedTextColor: Theme.accentText
        font.family: Theme.fontFamily
        font.pixelSize: 18
        clip: true

        Text {
            id: words
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            visible: entry.text === ""
            textFormat: Text.PlainText
            color: Theme.alpha(Theme.bone, 0.72)
            font: entry.font
            elide: Text.ElideRight
        }
    }

    // A round picture (none where effects can't be drawn)
    component Face: Item {
        id: frame
        property alias source: photo.source
        property real zoom: 1
        readonly property size pixels: Qt.size(Math.ceil(width * zoom * Screen.devicePixelRatio), Math.ceil(height * zoom * Screen.devicePixelRatio))
        visible: photo.status === Image.Ready && GraphicsInfo.api !== GraphicsInfo.Software

        Image {
            id: photo
            anchors.fill: parent
            sourceSize: Qt.size(256, 256)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
            layer.enabled: true
            layer.textureSize: frame.pixels
        }
        Rectangle {
            id: circle
            anchors.fill: parent
            radius: width / 2
            visible: false
            layer.enabled: true
            layer.textureSize: frame.pixels
        }
        MultiEffect {
            anchors.fill: parent
            source: photo
            maskEnabled: true
            maskSource: circle
            // (smooth edges)
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }
    }

    // Something to click, or to press Space or Enter on once Tab has come to
    // it, with a ring round it then
    component Press: MouseArea {
        id: area
        property real radius: height / 2
        signal act
        anchors.fill: parent
        hoverEnabled: true
        activeFocusOnTab: true
        onClicked: act()
        Keys.onSpacePressed: act()
        Keys.onReturnPressed: act()
        Keys.onEnterPressed: act()

        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            radius: area.radius + 4
            visible: area.activeFocus
            color: "transparent"
            border.width: 2
            border.color: Theme.bone
        }
    }
}
