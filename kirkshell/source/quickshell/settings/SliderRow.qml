import QtQuick
import QtQuick.Layouts
import qs.common

// A setting on a slider, with its value next to it
SettingRow {
    id: root

    property real value: 0
    property real from: 0
    property real to: 1
    property real step: 0.05
    property string valueText: ""
    signal moved(real value)

    KSlider {
        Layout.preferredWidth: 230
        wheelMoves: false
        value: root.value
        from: root.from
        to: root.to
        step: root.step
        onMoved: v => root.moved(v)
    }

    KText {
        Layout.preferredWidth: 52
        horizontalAlignment: Text.AlignRight
        text: root.valueText
        color: Theme.textMuted
    }
}
