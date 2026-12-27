import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.common
import qs.services

// The tray: the arrow that shows hidden icons, apps' tray icons, then the
// media controls (while something plays), the keyboard layout (with more
// than one) and the clipboard. Network, sound, Bluetooth and the battery
// are in the status button next to it.
Row {
    id: root

    required property var panel

    function trayId(item) {
        return item.id || item.title || "";
    }

    function isHidden(item) {
        const id = trayId(item);
        if (Settings.shownTrayItems.includes(id)) return false;
        if (Settings.hiddenTrayItems.includes(id)) return true;
        return item.status === Status.Passive;
    }

    readonly property var items: SystemTray.items.values
    readonly property var shownItems: items.filter(i => !isHidden(i))
    readonly property var hiddenItems: items.filter(i => isHidden(i))

    height: panel.thickness
    spacing: 0

    // Hidden icons
    TrayButton {
        panel: root.panel
        visible: root.hiddenItems.length > 0
        icon: "chevron-up"
        popupName: "tray-hidden"
        tooltip: "Hidden Icons"
    }

    // Apps' tray icons
    Repeater {
        model: ScriptModel {
            values: root.shownItems
        }

        TrayItem {
            required property var modelData
            item: modelData
            panel: root.panel
        }
    }

    TrayButton {
        panel: root.panel
        visible: Media.active
        icon: Media.playing ? "play" : "pause"
        popupName: "media"
        tooltip: Media.title(Media.player)
        subtext: Media.artist(Media.player)
        onClicked: m => { if (m.button === Qt.MiddleButton) Media.playPause(); }
    }

    // The keyboard layout, with more than one: click for the next one
    TrayButton {
        panel: root.panel
        visible: Keyboard.activeLayouts.length > 1
        label: Keyboard.activeLabel
        tooltip: "Keyboard Layout"
        subtext: Keyboard.activeName
        onClicked: m => {
            if (m.button === Qt.LeftButton) Keyboard.next();
            else if (m.button === Qt.RightButton) Ui.openSettings("keyboard");
        }
        onWheel: steps => {
            if (steps > 0) Keyboard.previous();
            else Keyboard.next();
        }
    }

    TrayButton {
        panel: root.panel
        icon: "clipboard-list"
        popupName: "clipboard"
        tooltip: "Clipboard"
        subtext: "Clipboard history"
    }
}
