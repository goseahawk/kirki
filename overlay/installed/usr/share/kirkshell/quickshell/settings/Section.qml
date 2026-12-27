import QtQuick
import QtQuick.Layouts
import qs.common

// A part of a settings page: a heading, a line of explanation, then its
// cards
ColumnLayout {
    id: section

    property string title: ""
    property string note: ""
    default property alias body: sectionBody.data

    Layout.fillWidth: true
    Layout.topMargin: 8
    spacing: 2

    KText {
        Layout.leftMargin: 4
        text: section.title
        font.weight: Font.DemiBold
    }
    Note {
        Layout.leftMargin: 4
        visible: section.note !== ""
        text: section.note
    }
    ColumnLayout {
        id: sectionBody
        Layout.fillWidth: true
        Layout.topMargin: 6
        spacing: 10
    }
}
