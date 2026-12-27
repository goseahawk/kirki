pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "signin.js" as Look

// Kirkshell's own settings, kept in ~/.config/kirkshell/settings.json.
// Changes made from the panel are saved there; edits to the file apply live.
Singleton {
    id: root

    readonly property string dir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/kirkshell"

    // Apps pinned to the panel, in order. "preferred://browser" and
    // "preferred://filemanager" mean your default browser and file manager.
    property alias pinned: adapter.pinned
    // Favorites in the application launcher
    property alias favorites: adapter.favorites
    // How often each app was started from the launcher (sorts search results)
    property alias launchCounts: adapter.launchCounts
    // Number of virtual desktops in the pager
    property alias desktops: adapter.desktops
    property alias panelHeight: adapter.panelHeight
    property alias floatingPanel: adapter.floatingPanel
    // The panel's apps in the middle (instead of next to the launcher), and
    // a show desktop button at its right end (Meta+D does the same)
    property alias centerApps: adapter.centerApps
    property alias showDesktopButton: adapter.showDesktopButton
    // A solid panel, pop-ups and menus, with no blur behind them (Hyprland
    // reads it too: it turns blur off)
    property alias reduceTransparency: adapter.reduceTransparency
    // Windows outlined in the accent color instead of a faint line (read by
    // Hyprland)
    property alias accentBorder: adapter.accentBorder
    // Clock: "" follows your language, "24h" or "12h" to choose
    property alias clockFormat: adapter.clockFormat
    // The clock's time format (for Qt.formatTime), with seconds or not
    function timeFormat(seconds) {
        let f;
        if (clockFormat === "24h") f = "HH:mm";
        else if (clockFormat === "12h") f = "h:mm AP";
        // (some languages have a narrow space before "PM", which few fonts do:
        // the one from another font makes the line taller, and the words lower)
        else f = Qt.locale().timeFormat(Locale.ShortFormat).replace(/\u202f/g, " ");
        if (seconds && f.indexOf(":ss") < 0) f = f.replace(/mm/, "mm:ss");
        return f;
    }
    // A date in your language ("ddd MMM d", say), the day before the month
    // where that is usual
    function dateText(date, format) {
        const l = Qt.locale();
        return l.toString(date, Look.dateFormat(format, l.dateFormat(Locale.ShortFormat)));
    }
    property alias showDate: adapter.showDate
    property alias showSeconds: adapter.showSeconds
    // Picture behind the windows; empty for the Kirkus wallpaper
    property alias wallpaper: adapter.wallpaper
    property alias doNotDisturb: adapter.doNotDisturb
    // Notification pop-ups: how long they stay (seconds; long ones stay up
    // to twice as long), where they are ("bottom-right", "top-right",
    // "top-left", "bottom-left"), the apps that have sent any (by desktop
    // file or app name, with the name and icon to show them by), and the
    // ones whose notifications only go in the list, without a pop-up
    property alias notificationSeconds: adapter.notificationSeconds
    property alias notificationPosition: adapter.notificationPosition
    property alias notificationApps: adapter.notificationApps
    property alias mutedApps: adapter.mutedApps
    // Tray icons to keep in the "show hidden icons" popup / always show
    property alias hiddenTrayItems: adapter.hiddenTrayItems
    property alias shownTrayItems: adapter.shownTrayItems
    // Windows (read by Hyprland; run "kirkshell reload" after changing):
    // tile them instead of floating, and title bars on floating windows
    property alias tiling: adapter.tiling
    property alias titleBars: adapter.titleBars
    // maximized windows float with a gap round them, like the panel
    property alias floatingMaximized: adapter.floatingMaximized
    // minimized windows go into their icon on the panel (and come back out)
    property alias animateMinimize: adapter.animateMinimize
    // a key press on a USB keyboard wakes the computer from sleep (read by
    // share/kirkshell-keyboard-wake as the computer goes to sleep)
    property alias keyboardWake: adapter.keyboardWake
    // apps given no title bar, or one, against what they ask for (window
    // classes; see services/TitleBars.qml)
    property alias noTitleBar: adapter.noTitleBar
    property alias withTitleBar: adapter.withTitleBar
    // the files in the Desktop folder as icons on the desktop: their size,
    // and the screen they are on ("": the top-left one)
    property alias desktopIcons: adapter.desktopIcons
    property alias desktopIconSize: adapter.desktopIconSize
    property alias desktopIconsScreen: adapter.desktopIconsScreen
    // When you leave the computer alone (seconds, 0 for never; read by
    // "kirkshell idle daemon", which Kirkshell restarts when they change):
    // dim the screen first, lock it, turn it off, and sleep on battery and
    // plugged in
    property alias dimScreen: adapter.dimScreen
    property alias lockAfter: adapter.lockAfter
    property alias screenOffAfter: adapter.screenOffAfter
    property alias sleepOnBattery: adapter.sleepOnBattery
    property alias sleepPluggedIn: adapter.sleepPluggedIn
    // The power button: "logout" (the log out screen), "sleep", "lock",
    // "shutdown" or "nothing"
    property alias powerButton: adapter.powerButton
    // A warning when the battery is down to this many percent (0: none)
    property alias lowBattery: adapter.lowBattery

    // Changes to settings saved by older versions, each made once:
    // 1. Kirkshell Settings takes System Settings' place in the panel (System
    //    Settings can't change Kirkshell's screens, touchpad or mouse).
    // 2. One virtual desktop instead of four, unless you chose another number
    //    (4 was the default, so it is taken as not chosen). Hyprland makes
    //    the same change as it reads the settings (hypr/kirkshell/session.lua).
    // 3. The new look's taller panel (48 pixels) instead of the old default
    //    of 44, again unless you chose another height.
    function upgrade() {
        if (adapter.settingsVersion < 1) upgradeTo1();
        if (adapter.settingsVersion < 2) {
            if (adapter.desktops === 4) adapter.desktops = 1;
            adapter.settingsVersion = 2;
        }
        if (adapter.settingsVersion < 3) {
            if (adapter.panelHeight === 44) adapter.panelHeight = 48;
            adapter.settingsVersion = 3;
        }
    }

    function upgradeTo1() {
        const pinned = Array.from(adapter.pinned);
        const i = pinned.indexOf("systemsettings.desktop");
        if (pinned.indexOf("kirkshell-settings.desktop") < 0) {
            if (i >= 0) pinned[i] = "kirkshell-settings.desktop";
            else pinned.unshift("kirkshell-settings.desktop");
        }
        adapter.pinned = pinned;
        const favorites = Array.from(adapter.favorites);
        if (favorites.indexOf("kirkshell-settings.desktop") < 0) {
            const j = favorites.indexOf("systemsettings.desktop");
            favorites.splice(j >= 0 ? j : favorites.length, 0, "kirkshell-settings.desktop");
        }
        adapter.favorites = favorites;
        adapter.settingsVersion = 1;
    }

    function save() {
        file.writeAdapter();
    }

    FileView {
        id: file

        path: root.dir + "/settings.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        onLoaded: root.upgrade()
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) {
                adapter.settingsVersion = 3;
                Quickshell.execDetached(["mkdir", "-p", root.dir]);
                saveLater.restart();
            }
        }

        JsonAdapter {
            id: adapter

            property list<string> pinned: ["kirkshell-settings.desktop", "org.kde.discover.desktop", "preferred://filemanager", "preferred://browser"]
            property list<string> favorites: ["preferred://browser", "kirkshell-settings.desktop", "preferred://filemanager", "org.kde.konsole.desktop", "org.kde.discover.desktop", "org.kde.kate.desktop"]
            property var launchCounts: ({})
            property int desktops: 1
            property int panelHeight: 48
            property bool floatingPanel: true
            property bool centerApps: false
            property bool showDesktopButton: false
            property bool reduceTransparency: false
            property bool accentBorder: false
            property string clockFormat: ""
            property bool showDate: true
            property bool showSeconds: false
            property string wallpaper: ""
            property bool doNotDisturb: false
            property int notificationSeconds: 5
            property string notificationPosition: "bottom-right"
            property var notificationApps: ({})
            property list<string> mutedApps: []
            property list<string> hiddenTrayItems: []
            property list<string> shownTrayItems: []
            property bool tiling: false
            property bool titleBars: true
            property bool floatingMaximized: true
            property bool animateMinimize: true
            property bool keyboardWake: true
            property var noTitleBar: []
            property var withTitleBar: []
            property bool desktopIcons: true
            property int desktopIconSize: 48
            property string desktopIconsScreen: ""
            property bool dimScreen: true
            property int lockAfter: 300
            property int screenOffAfter: 600
            property int sleepOnBattery: 900
            property int sleepPluggedIn: 0
            property string powerButton: "logout"
            property int lowBattery: 10
            // Which of the changes in upgrade() are done
            property int settingsVersion: 0
        }
    }

    Timer {
        id: saveLater
        interval: 500
        onTriggered: file.writeAdapter()
    }
}
