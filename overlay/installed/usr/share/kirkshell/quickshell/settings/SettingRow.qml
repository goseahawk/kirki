import QtQuick
import QtQuick.Layouts
import qs.common

// One setting in a Card: its name, with a note under it, on the left, and
// what sets it (put inside the row) on the right. `below` puts that under
// the words instead, for wide things.
Item {
    id: row

    property string title: ""
    property string note: ""
    property color noteColor: Theme.textMuted
    property bool below: false
    // Clicking the words counts too (switches)
    property bool clickable: false
    // Its name is gray while the setting can't be changed (what sets it dims
    // itself)
    property bool dimWords: true
    default property alias control: slot.data

    signal clicked

    readonly property int pad: 16
    // Nothing shown above it in the card: no line needed
    readonly property bool first: {
        const all = parent ? parent.children : [];
        for (let i = 0; i < all.length; i++) {
            if (all[i] === row) return true;
            if (all[i].visible && all[i].height > 0) return false;
        }
        return true;
    }

    Layout.fillWidth: true
    implicitWidth: 400
    implicitHeight: below ? words.y + words.height + 12 + slot.implicitHeight + 16
                          : Math.max(title === "" ? 40 : 54, words.implicitHeight + 22, slot.implicitHeight + 18)

    Rectangle {
        visible: !row.first
        x: row.pad
        width: row.width - row.pad * 2
        height: 1
        color: Theme.edge
    }

    MouseArea {
        anchors.fill: parent
        enabled: row.clickable
        onClicked: row.clicked()
    }

    Column {
        id: words
        x: row.pad
        y: row.below ? 14 : Math.round((row.height - height) / 2)
        width: row.width - row.pad * 2 - (row.below || slot.implicitWidth === 0 ? 0 : slot.implicitWidth + 20)
        spacing: 2

        KText {
            width: parent.width
            visible: row.title !== ""
            text: row.title
            color: row.enabled || !row.dimWords ? Theme.text : Theme.textMuted
            font.weight: Font.Medium
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
        }

        KText {
            width: parent.width
            visible: row.note !== ""
            text: row.note
            color: row.noteColor
            font.pointSize: Theme.smallFontSize
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
        }
    }

    RowLayout {
        id: slot
        x: row.below ? row.pad : row.width - row.pad - width
        y: row.below ? words.y + words.height + 12 : Math.round((row.height - height) / 2)
        width: row.below ? row.width - row.pad * 2 : implicitWidth
        spacing: 8
    }
}
