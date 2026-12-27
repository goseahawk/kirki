import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services
import qs.popups

// The panel along the bottom of each screen: a rounded, see-through bar
// (Hyprland blurs what is behind it) with the launcher, the virtual desktops,
// your apps, the tray, the status button (quick settings) and the clock.
PanelWindow {
    id: panel

    required property var modelData

    readonly property bool floating: Settings.floatingPanel
    readonly property int gap: floating ? 8 : 0
    readonly property int thickness: Math.max(32, Settings.panelHeight)
    readonly property int iconSize: thickness >= 40 ? 22 : 16
    // (line icons fill more of their square than apps' tray icons)
    readonly property int lineIconSize: thickness >= 40 ? 18 : 16

    screen: modelData
    color: "transparent"
    implicitHeight: thickness
    WlrLayershell.namespace: "kirkshell-panel"
    WlrLayershell.layer: WlrLayer.Top

    anchors {
        bottom: true
        left: true
        right: true
    }

    margins {
        left: gap
        right: gap
        bottom: gap
    }

    // Where a button is, for placing its pop-up (screen coordinates)
    function centerOf(item) {
        return item.mapToItem(null, item.width / 2, 0).x + gap;
    }

    // Where an item is on the screen (a rect in screen coordinates)
    function rectOf(item) {
        const p = item.mapToItem(null, 0, 0);
        return Qt.rect(gap + p.x, screen.height - gap - height + p.y, item.width, item.height);
    }

    function togglePopup(name, item, data) {
        Ui.toggle(name, panel.screen, centerOf(item), data);
    }

    // Kirkshell sizes maximized windows to reach up to the panel, so it is
    // told when the panel's size changes (once Hyprland has the new size).
    onThicknessChanged: refitMaximized.restart()
    onGapChanged: refitMaximized.restart()
    Timer {
        id: refitMaximized
        interval: 250
        onTriggered: Ui.hypr("kirkshell.refit_maximized()")
    }

    Rectangle {
        id: background
        anchors.fill: parent
        radius: panel.floating ? Math.round(panel.thickness * 0.36) : 0
        color: Theme.glassSurface
        border.width: panel.floating ? 1 : 0
        border.color: Theme.edge

        Rectangle {
            visible: !panel.floating
            anchors.top: parent.top
            width: parent.width
            height: 1
            color: Theme.edge
        }
    }

    RowLayout {
        id: row
        anchors.fill: parent
        anchors.leftMargin: 6
        anchors.rightMargin: 6
        spacing: 4

        LauncherButton {
            panel: panel
            Layout.fillHeight: true
        }

        Pager {
            panel: panel
            Layout.fillHeight: true
            Layout.topMargin: 5
            Layout.bottomMargin: 5
            visible: Settings.desktops > 1
        }

        PanelApps {
            id: apps
            panel: panel
            // (where it starts on the panel, to put the apps in the middle)
            leftEdge: row.x + x
            Layout.fillWidth: true
            Layout.fillHeight: true
        }

        Tray {
            panel: panel
            Layout.fillHeight: true
        }

        StatusButton {
            panel: panel
            Layout.fillHeight: true
        }

        Clock {
            panel: panel
            Layout.fillHeight: true
        }

        ShowDesktop {
            panel: panel
            visible: Settings.showDesktopButton
            Layout.fillHeight: true
        }
    }

    // Pop-ups of this panel. The launcher is made ahead, so that it opens at
    // once, but only when the panel is there (or it is opened before that).
    LazyLoader {
        id: launcher
        loading: true
        Launcher { targetScreen: panel.screen; panelWindow: panel }
    }
    readonly property bool launcherWanted: Ui.popupScreen === panel.screen && Ui.popup === "launcher"
    onLauncherWantedChanged: if (launcherWanted) launcher.active = true

    LazyLoader {
        active: Ui.popupScreen === panel.screen && Ui.popup === "calendar"
        CalendarPopup { targetScreen: panel.screen; panelWindow: panel }
    }

    LazyLoader {
        active: Ui.popupScreen === panel.screen && Ui.popup === "quick"
        QuickSettings { targetScreen: panel.screen; panelWindow: panel }
    }

    LazyLoader {
        active: Ui.popupScreen === panel.screen && Ui.popup === "volume"
        VolumePopup { targetScreen: panel.screen; panelWindow: panel }
    }

    LazyLoader {
        active: Ui.popupScreen === panel.screen && Ui.popup === "network"
        NetworkPopup { targetScreen: panel.screen; panelWindow: panel }
    }

    LazyLoader {
        active: Ui.popupScreen === panel.screen && Ui.popup === "bluetooth"
        BluetoothPopup { targetScreen: panel.screen; panelWindow: panel }
    }

    LazyLoader {
        active: Ui.popupScreen === panel.screen && Ui.popup === "battery"
        BatteryPopup { targetScreen: panel.screen; panelWindow: panel }
    }

    LazyLoader {
        active: Ui.popupScreen === panel.screen && Ui.popup === "media"
        MediaPopup { targetScreen: panel.screen; panelWindow: panel }
    }

    LazyLoader {
        active: Ui.popupScreen === panel.screen && Ui.popup === "clipboard"
        ClipboardPopup { targetScreen: panel.screen; panelWindow: panel }
    }

    LazyLoader {
        active: Ui.popupScreen === panel.screen && Ui.popup === "tray-hidden"
        HiddenTrayPopup { targetScreen: panel.screen; panelWindow: panel }
    }

    LazyLoader {
        active: Ui.popupScreen === panel.screen && Ui.popup === "task-menu"
        TaskMenu { targetScreen: panel.screen; panelWindow: panel }
    }
}
