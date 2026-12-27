import QtQuick
import qs.common
import qs.settings

// History, a part of Updates: every update this computer has had
SettingsPage {
    id: page

    readonly property var computer: Kirkus.computer

    title: "History"
    back: "updates"
    backName: "Updates"
    description: computer.now === null ? ""
               : computer.history.length > 0 ? "This computer's updates, the last one first."
               : "This computer hasn't been updated yet."

    onShown: computer.use(page)
    Component.onDestruction: computer.leave(page)

    // "Today, 10:02", with the time as the panel's clock has it
    function when(row) {
        return row.day + ", " + Qt.formatTime(new Date(row.when * 1000), Settings.timeFormat(false));
    }

    ListBox {
        id: list
        visible: page.computer.history.length > 0

        Repeater {
            model: page.computer.history

            Item {
                id: row

                required property var modelData
                required property int index

                width: list.rowWidth
                height: words.height + 18

                RowLine { first: row.index === 0 }

                LineIcon {
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    name: row.modelData.ok ? "check" : "triangle-alert"
                    size: 18
                    color: row.modelData.ok ? Theme.positive : Theme.negative
                }
                Column {
                    id: words
                    x: 40
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 50

                    KText {
                        width: parent.width
                        text: row.modelData.what
                    }
                    KText {
                        width: parent.width
                        text: page.when(row.modelData) + (row.modelData.software ? "  ·  " + row.modelData.software : "")
                        color: Theme.textMuted
                        font.pointSize: Theme.smallFontSize
                    }
                }
            }
        }
    }
}
