import QtQuick
import QtQuick.Layouts
import qs.common
import qs.settings

// kirki on Kirkshell Settings' About page: its version, the system software it has, how its updates stand, and a
// way to Updates.
Card {
    id: card

    // "December 24, 2026", or "24 December 2026", as Settings writes dates
    function day(iso) {
        const d = new Date(iso + "T12:00:00");
        return isNaN(d) ? iso : Settings.dateText(d, "MMMM d, yyyy").replace(/^(\d.*),/, "$1");
    }

    visible: Kirkus.version !== ""

    RowLayout {
        Layout.fillWidth: true
        Layout.margins: 16
        spacing: 14

        Image {
            source: "file:///usr/share/icons/hicolor/scalable/apps/kirkus-logo.svg"
            sourceSize: Qt.size(44 * Screen.devicePixelRatio, 44 * Screen.devicePixelRatio)
            Layout.preferredWidth: 44
            Layout.preferredHeight: 44
            Layout.alignment: Qt.AlignTop
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            KText {
                Layout.fillWidth: true
                text: "kirki " + Kirkus.version + (Kirkus.unreleased ? " and unreleased changes" : "")
                font.pointSize: Theme.fontSize + 2
                font.weight: Font.DemiBold
            }
            KText {
                Layout.fillWidth: true
                text: Kirkus.archMode ? "System software from Arch Linux ARM and Asahi ALARM"
                    : Kirkus.archDate !== "" ? "System software from " + card.day(Kirkus.archDate) : ""
                visible: text !== ""
                color: Theme.textMuted
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
            }
            KText {
                Layout.fillWidth: true
                Layout.topMargin: 4
                visible: text !== ""
                text: Kirkus.text
                color: Theme.accentWords
                font.weight: Font.Medium
            }
        }

        KButton {
            Layout.alignment: Qt.AlignVCenter
            text: "Check for Updates"
            onClicked: {
                Ui.settingsPage = "updates";
                Kirkus.computer.ask("check");
            }
        }
    }
}
