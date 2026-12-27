import QtQuick

// An on/off switch: a round knob that slides over a track, filled with the
// accent color when on
Item {
    id: root

    property bool checked: false
    signal toggled(bool checked)

    implicitWidth: 40
    implicitHeight: 22
    opacity: enabled ? 1 : 0.5
    activeFocusOnTab: true

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? (mouse.containsMouse ? Qt.lighter(Theme.accent, 1.07) : Theme.accent)
                            : Theme.alpha(Theme.text, mouse.containsMouse ? 0.28 : 0.22)
        border.width: root.activeFocus ? 2 : 0
        border.color: root.checked ? Theme.text : Theme.accent
        Behavior on color { ColorAnimation { duration: Theme.shortAnim } }

        Rectangle {
            width: parent.height - 6
            height: width
            radius: width / 2
            y: 3
            x: root.checked ? parent.width - width - 3 : 3
            color: Theme.white
            Behavior on x { NumberAnimation { duration: Theme.popAnim; easing.type: Easing.OutCubic } }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.toggled(!root.checked)
    }

    Keys.onSpacePressed: toggled(!checked)
    Keys.onReturnPressed: toggled(!checked)
    Keys.onEnterPressed: toggled(!checked)
}
