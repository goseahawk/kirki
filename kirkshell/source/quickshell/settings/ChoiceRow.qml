import QtQuick
import qs.common

// A setting chosen from a list (a KComboBox)
SettingRow {
    id: root

    property var options: []
    property var value
    property Item popupLayer: null
    readonly property alias box: box
    signal activated(var value)

    KComboBox {
        id: box
        popupLayer: root.popupLayer
        options: root.options
        value: root.value
        onActivated: v => root.activated(v)
    }
}
