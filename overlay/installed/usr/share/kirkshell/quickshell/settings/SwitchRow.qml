import QtQuick
import qs.common

// A setting that is on or off
SettingRow {
    id: root

    property bool checked: false
    signal toggled(bool checked)

    clickable: true
    onClicked: toggled(!checked)

    KSwitch {
        checked: root.checked
        onToggled: c => root.toggled(c)
    }
}
