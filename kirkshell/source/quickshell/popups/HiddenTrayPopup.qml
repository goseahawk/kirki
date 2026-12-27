import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import qs.common

// Tray icons that are hidden from the panel ("Hidden Icons")
PanelPopup {
    id: root

    popupName: "tray-hidden"
    popupWidth: 300
    popupHeight: Math.min(420, col.implicitHeight + 32)
    radius: Theme.hugeRadius

    function trayId(item) {
        return item.id || item.title || "";
    }

    readonly property var items: SystemTray.items.values.filter(i => {
        const id = trayId(i);
        if (Settings.shownTrayItems.includes(id)) return false;
        if (Settings.hiddenTrayItems.includes(id)) return true;
        return i.status === Status.Passive;
    })

    // Keep an icon on the panel, or hide it again
    function toggleShown(item) {
        const id = trayId(item);
        const shown = Settings.shownTrayItems.filter(x => x !== id);
        const hidden = Settings.hiddenTrayItems.filter(x => x !== id);
        if (item.status === Status.Passive) shown.push(id);
        Settings.shownTrayItems = shown;
        Settings.hiddenTrayItems = hidden;
    }

    Flickable {
        anchors.fill: parent
        anchors.margins: 16
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: col
            width: parent.width
            spacing: 2

            PopupHeader { title: "Hidden Icons" }

            Repeater {
                model: root.items

                RowLayout {
                    id: line
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 2

                    TrayItem {
                        item: line.modelData
                        menuWindow: root
                        showTitle: true
                        Layout.fillWidth: true
                    }

                    RoundButton {
                        icon: "pin"
                        tooltip: "Always show on the panel"
                        onClicked: root.toggleShown(line.modelData)
                    }
                }
            }

            KText {
                visible: root.items.length === 0
                text: "No hidden icons"
                color: Theme.textMuted
                Layout.margins: 8
            }
        }
    }
}
