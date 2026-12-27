pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

// Which panel pop-up is open, and on which screen.
Singleton {
    id: root

    // Panel pop-ups: "launcher", "calendar", "volume", "network", ...
    property string popup: ""
    property var popupScreen: null
    // Horizontal center (in screen coordinates) of the button that opened it
    property real popupX: 0
    // Extra data for the pop-up (for example the task a menu is for)
    property var popupData: null
    // The pop-up this one was opened from (quick settings), which its back
    // button goes back to
    property string popupParent: ""
    // Notifications are in the clock's pop-up now
    readonly property var popupAliases: ({ "notifications": "calendar" })

    // The app being dragged out of the launcher (to drop it on the panel)
    property var draggedApp: null
    property bool logoutVisible: false
    // Screen the log out screen's buttons are shown on
    property var logoutScreen: null

    readonly property bool inHyprland: !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")

    // The Kirkshell Settings window, and the page it shows
    property bool settingsOpen: false
    property string settingsPage: "displays"

    // Kirkshell Settings' pages, in the order and groups of its sidebar, each
    // with a line icon, and the words "Find a setting" (and the launcher's
    // search) look for
    // (kirkus: with its own, which kirkus/KirkusShell.qml hands over)
    property var withKirkus: null
    readonly property var settingsPages: withKirkus ? withKirkus.pages : kirkshellPages
    readonly property var kirkshellPages: [
        { id: "displays", group: "devices", name: "Displays", icon: "monitor",
          words: "screens monitors resolution scale refresh rate arrange lid laptop screen turn off mirror rotate" },
        { id: "sound", group: "devices", name: "Sound", icon: "volume",
          words: "audio volume speakers headphones microphone output input apps" },
        { id: "network", group: "devices", name: "Network", icon: "wifi",
          words: "wi-fi wifi wireless internet wired ethernet vpn password" },
        { id: "bluetooth", group: "devices", name: "Bluetooth", icon: "bluetooth",
          words: "devices pair headphones mouse keyboard" },
        { id: "printers", group: "devices", name: "Printers", icon: "printer",
          words: "print printing cups" },
        { id: "power", group: "devices", name: "Power", icon: "battery-level-60",
          words: "battery sleep suspend idle lock screen dim power button energy" },
        { id: "notifications", group: "personal", name: "Notifications", icon: "bell",
          words: "do not disturb pop-ups apps" },
        { id: "appearance", group: "personal", name: "Appearance", icon: "palette",
          words: "dark mode light colors accent theme fonts icons pointer cursor transparency blur see-through login screen" },
        { id: "desktop", group: "personal", name: "Desktop", icon: "wallpaper",
          words: "wallpaper background icons panel height floating clock date seconds show desktop apps in the middle" },
        { id: "windows", group: "personal", name: "Windows", icon: "app-window",
          words: "title bars tiling floating maximize minimize animation virtual desktops outline border" },
        { id: "touchpad", group: "input", name: "Touchpad", icon: "touchpad",
          words: "trackpad tap to click scrolling natural speed gestures right-click" },
        { id: "mouse", group: "input", name: "Mouse", icon: "mouse",
          words: "pointer speed acceleration scrolling buttons left-handed" },
        { id: "keyboard", group: "input", name: "Keyboard", icon: "keyboard",
          words: "layouts languages repeat delay num lock numlock wake usb" },
        { id: "apps", group: "system", name: "Default Apps", icon: "layout-grid",
          words: "default browser web email file manager terminal text editor" },
        { id: "startup", group: "system", name: "Startup Apps", icon: "rocket",
          words: "autostart login log in" },
        { id: "users", group: "system", name: "Users", icon: "users",
          words: "accounts password picture name administrator log in automatically" },
        { id: "region", group: "system", name: "Region & Language", icon: "languages",
          words: "language locale formats units" },
        { id: "datetime", group: "system", name: "Date & Time", icon: "clock",
          words: "time zone clock 24-hour 12-hour" },
        { id: "about", group: "system", name: "About", icon: "info",
          words: "computer name hostname system information version memory" }
    ]

    // The pages whose name or words have all the words of a search in them
    function findSettings(query) {
        const words = String(query).toLowerCase().split(/\s+/).filter(w => w !== "");
        if (words.length === 0) return settingsPages;
        return settingsPages.filter(p => {
            const hay = (p.name + " " + p.words).toLowerCase();
            return words.every(w => hay.indexOf(w) >= 0);
        });
    }

    // Other names people use for the pages
    readonly property var settingsPageNames: withKirkus ? withKirkus.names : kirkshellPageNames   // kirkus
    readonly property var kirkshellPageNames: ({
        "display": "displays", "screen": "displays", "screens": "displays",
        "monitor": "displays", "monitors": "displays",
        "trackpad": "touchpad", "keyboards": "keyboard", "layout": "keyboard", "layouts": "keyboard",
        "wallpaper": "desktop", "panel": "desktop",
        "window": "windows", "titlebars": "windows",
        "defaults": "apps", "default-apps": "apps", "defaultapps": "apps", "applications": "apps",
        "energy": "power", "battery": "power", "idle": "power", "sleep": "power",
        "notification": "notifications",
        "audio": "sound", "volume": "sound", "speakers": "sound", "microphone": "sound",
        "wifi": "network", "wi-fi": "network", "internet": "network", "networks": "network",
        "bt": "bluetooth",
        "colors": "appearance", "theme": "appearance", "fonts": "appearance",
        "icons": "appearance", "cursor": "appearance", "look": "appearance",
        "printer": "printers", "printing": "printers", "print": "printers",
        "autostart": "startup", "startup-apps": "startup", "startupapps": "startup",
        "user": "users", "account": "users", "accounts": "users", "password": "users",
        "language": "region", "languages": "region", "locale": "region", "formats": "region",
        "date": "datetime", "time": "datetime", "date-time": "datetime", "clock": "datetime",
        "timezone": "datetime", "time-zone": "datetime",
        "info": "about", "computer": "about", "system": "about", "hostname": "about"
    })

    // Open Kirkshell Settings (at a page: displays, sound, network,
    // bluetooth, printers, power, notifications, appearance, touchpad,
    // mouse, keyboard, desktop, windows, apps, startup, users, region,
    // datetime, about), or bring it to the front if it is open.
    function openSettings(page) {
        if (page) {
            const name = String(page).toLowerCase();
            settingsPage = settingsPageNames[name] || name;
        }
        if (!settingsOpen) {
            settingsOpen = true;
            return;
        }
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; i++) {
            if (list[i].title === "Kirkshell Settings") {
                hypr("kirkshell.activate('" + list[i].address + "')");
                return;
            }
        }
    }

    function open(name, screen, x, data, parent) {
        name = popupAliases[name] || name;
        popupData = data === undefined ? null : data;
        popupParent = parent || "";
        popupScreen = screen;
        popupX = x;
        popup = name;
    }

    function toggle(name, screen, x, data) {
        name = popupAliases[name] || name;
        if (popup === name && popupScreen === screen) close();
        else open(name, screen, x, data);
    }

    // From a pop-up opened from another one: back to that one
    function back() {
        if (popupParent !== "") open(popupParent, popupScreen, popupX);
    }

    function close() {
        popup = "";
        popupData = null;
        popupParent = "";
    }

    // The screen with keyboard focus (where new pop-ups should appear)
    function focusedScreen() {
        const mon = Hyprland.focusedMonitor;
        const screens = Quickshell.screens;
        if (mon) {
            for (let i = 0; i < screens.length; i++)
                if (screens[i].name === mon.name) return screens[i];
        }
        return screens.length > 0 ? screens[0] : null;
    }

    // Open a pop-up from a keyboard shortcut: at the left or right end of
    // the focused screen's panel.
    function openFromShortcut(name, side) {
        const s = focusedScreen();
        if (!s) return;
        name = popupAliases[name] || name;
        if (popup === name && popupScreen === s) { close(); return; }
        open(name, s, side === "left" ? 0 : s.width, null);
    }

    // Ask Hyprland to run one of the window actions in Kirkshell's config
    function hypr(call) {
        Hyprland.dispatch(call);
    }

    function run(command) {
        Quickshell.execDetached(["sh", "-c", command]);
    }
}
