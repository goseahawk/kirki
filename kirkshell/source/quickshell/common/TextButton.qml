import QtQuick

// Words to click, in the accent color ("Clear All")
KText {
    id: root

    signal clicked

    rightPadding: 4
    color: mouse.containsMouse ? Theme.text : Theme.accentWords
    font.pointSize: Theme.smallFontSize
    font.weight: Font.Medium

    MouseArea {
        id: mouse
        anchors.fill: parent
        anchors.margins: -5
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
