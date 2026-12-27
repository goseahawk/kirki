import QtQuick
import QtQuick.Layouts
import qs.common

// A card of settings: rows (SettingRow, SwitchRow, ChoiceRow, SliderRow,
// ValueRow) under one another, with thin lines between them
Rectangle {
    id: card

    default property alias rows: col.data

    Layout.fillWidth: true
    implicitWidth: 400
    implicitHeight: col.implicitHeight
    radius: Theme.cardRadius
    color: Theme.card
    border.width: 1
    border.color: Theme.edge

    ColumnLayout {
        id: col
        width: card.width
        spacing: 0
    }
}
