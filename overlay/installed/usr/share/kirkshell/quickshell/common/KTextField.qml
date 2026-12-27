import QtQuick

// A one-line text box: a soft filled shape, outlined in the accent color
// while you type in it
Rectangle {
    id: root

    property alias text: input.text
    property alias input: input
    property string placeholder: ""
    property bool password: false
    property string icon: ""
    // What's in it can't be used
    property bool invalid: false

    signal accepted
    // Every key press, before the text box handles it (set
    // event.accepted to stop it)
    signal keyPressed(var event)

    implicitWidth: 240
    implicitHeight: 36
    radius: Theme.radius
    // (see-through, so it shows on cards and pop-ups alike)
    color: Theme.alpha(Theme.text, Theme.dark ? 0.07 : 0.065)
    border.width: invalid || input.activeFocus ? 2 : 0
    border.color: invalid ? Theme.negative : Theme.accent

    function forceFocus() {
        input.forceActiveFocus();
    }

    LineIcon {
        id: leading
        anchors.left: parent.left
        anchors.leftMargin: 11
        anchors.verticalCenter: parent.verticalCenter
        name: root.icon
        size: 16
        visible: root.icon !== ""
    }

    TextInput {
        id: input
        anchors.left: leading.visible ? leading.right : parent.left
        anchors.leftMargin: leading.visible ? 8 : 12
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.text
        selectionColor: Theme.accentFill
        selectedTextColor: Theme.accentText
        font.family: Theme.fontFamily
        font.pointSize: Theme.fontSize
        echoMode: root.password ? TextInput.Password : TextInput.Normal
        clip: true
        onAccepted: root.accepted()
        Keys.onPressed: event => root.keyPressed(event)

        KText {
            anchors.fill: parent
            text: root.placeholder
            color: Theme.textMuted
            visible: input.text === "" && !input.preeditText
        }
    }
}
