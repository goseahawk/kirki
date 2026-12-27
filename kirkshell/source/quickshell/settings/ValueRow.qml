import QtQuick
import QtQuick.Layouts
import qs.common

// Something to read in a Card: its name on the left, what it is on the right
SettingRow {
    id: root

    property string value: ""

    implicitHeight: Math.max(42, shown.implicitHeight + 20)

    KText {
        id: shown
        Layout.maximumWidth: Math.round(root.width * 0.62)
        horizontalAlignment: Text.AlignRight
        text: root.value
        color: Theme.textMuted
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
    }
}
