import QtQuick

// A small button with round ends ("All Apps", the launcher's categories,
// the buttons of a notification)
Item {
    id: root

    property string text: ""
    property string icon: ""
    // Chosen, or the one to use: filled softly in the accent color
    property bool checked: false
    // An arrow at the end: there is more behind it
    property bool arrow: false
    property int weight: checked ? Font.DemiBold : Font.Normal

    signal clicked

    implicitWidth: row.implicitWidth + 24
    implicitHeight: 30

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? Theme.alpha(Theme.accent, mouse.pressed ? 0.42 : mouse.containsMouse ? 0.34 : 0.26)
                            : Theme.alpha(Theme.text, mouse.pressed ? 0.18 : mouse.containsMouse ? 0.12 : 0.06)
        Behavior on color { ColorAnimation { duration: Theme.shortAnim } }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 5

        LineIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.icon !== ""
            name: root.icon
            size: 14
        }
        KText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            font.pointSize: Theme.smallFontSize
            font.weight: root.weight
        }
        LineIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.arrow
            name: "chevron-right"
            size: 14
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
