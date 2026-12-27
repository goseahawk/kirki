import QtQuick
import QtQuick.Layouts
import qs.common

// A page of Kirkshell Settings: its title, then its settings, which scroll
// when the window is too small to show them all.
Item {
    id: page

    property string title: ""
    property string description: ""
    // kirkus: the page this one is a part of ("updates"), with a way back to it above the title, and its name
    property string back: ""
    property string backName: ""
    // The window's DropDownLayer, for the choice boxes
    property Item popupLayer: null
    default property alias content: body.data

    // When the page comes into view, also when the window opens on it (for
    // pages that read things afresh then)
    signal shown()
    onVisibleChanged: if (visible) shown()
    Component.onCompleted: Qt.callLater(() => {
        if (page.visible) page.shown();
    })

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight + 64
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: column
            // (not too wide on a big window)
            width: Math.min(flick.width - 64, 840)
            x: Math.round((flick.width - width) / 2)
            y: 26
            spacing: 4

            // kirkus: the way back to the page this one is a part of
            Item {
                visible: page.back !== ""
                Layout.bottomMargin: 6
                implicitWidth: backRow.implicitWidth
                implicitHeight: backRow.implicitHeight

                Row {
                    id: backRow
                    spacing: 2

                    LineIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "chevron-left"
                        size: 16
                        color: backWords.color
                    }
                    KText {
                        id: backWords
                        text: page.backName
                        color: backMouse.containsMouse ? Theme.text : Theme.accentWords
                        font.weight: Font.Medium
                    }
                }
                MouseArea {
                    id: backMouse
                    anchors.fill: parent
                    anchors.margins: -5
                    hoverEnabled: true
                    onClicked: Ui.settingsPage = page.back
                }
            }

            KText {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: page.title
                font.pointSize: Theme.titleFontSize
                font.weight: Font.DemiBold
            }

            KText {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                visible: page.description !== ""
                text: page.description
                color: Theme.textMuted
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
            }

            ColumnLayout {
                id: body
                Layout.fillWidth: true
                Layout.topMargin: 16
                spacing: 16
            }
        }
    }

    // Where on a long page you are
    Rectangle {
        visible: flick.contentHeight > flick.height
        anchors.right: parent.right
        anchors.rightMargin: 3
        y: 4 + (flick.height - 8 - height) * (flick.contentY / Math.max(1, flick.contentHeight - flick.height))
        width: 4
        height: Math.max(30, (flick.height - 8) * flick.height / Math.max(1, flick.contentHeight))
        radius: 2
        color: Theme.alpha(Theme.text, 0.25)
    }
}
