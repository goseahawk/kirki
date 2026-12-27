import QtQuick
import QtQuick.Layouts

// Title row at the top of a pop-up, with room for buttons on the right,
// and a back button when it was opened from quick settings
RowLayout {
    id: root

    property string title: ""
    default property alias buttons: extra.data

    Layout.fillWidth: true
    Layout.preferredHeight: 36
    spacing: 10

    RoundButton {
        visible: Ui.popupParent !== ""
        icon: "chevron-left"
        tooltip: "Back"
        onClicked: Ui.back()
    }

    KText {
        text: root.title
        font.pointSize: Theme.fontSize + 2
        font.weight: Font.DemiBold
        Layout.fillWidth: true
        Layout.leftMargin: Ui.popupParent !== "" ? 0 : 4
    }

    Row {
        id: extra
        spacing: 10
        Layout.alignment: Qt.AlignVCenter
    }
}
