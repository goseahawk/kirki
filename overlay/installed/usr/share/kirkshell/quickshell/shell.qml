//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.common
import qs.services
import qs.panel
import qs.notifications
import qs.osd
import qs.lock
import qs.logout
import qs.switcher
import qs.wallpaper
import qs.settings
import qs.effects
import qs.overview
import qs.auth
// kirkus: what it adds to the shell
import qs.kirkus

// Kirkshell: a desktop shell for Hyprland, in the Kirkus style
ShellRoot {
    id: shell

    Variants {
        model: Quickshell.screens
        Wallpaper {}
    }

    Variants {
        model: Quickshell.screens
        Panel {}
    }

    Variants {
        model: Quickshell.screens
        Logout {}
    }

    // windows going into their icon on the panel when minimized
    Variants {
        model: Quickshell.screens
        MinimizeOverlay {}
    }

    // all the windows side by side (swipe up with three or four fingers)
    Variants {
        model: Quickshell.screens
        OverviewWindow {}
    }

    // How Qt and KDE apps look when Plasma isn't installed; GTK apps' colors
    // and window buttons, and Kate's editor; the icons, with folders in the
    // accent color; and the login screen
    Component.onCompleted: {
        AppLook.start();
        AppStyles.start();
        IconTheme.start();
        LoginScreen.start();
    }

    Toasts {}
    OsdWindow {}
    // the admin password prompt
    AuthPrompt {}
    SwitcherWindow {}
    Lock {}

    // Kirkshell Settings: a quarter of the whole shell, so it is only loaded
    // when it is opened (it still needs its import, or Quickshell doesn't
    // find the files next to it)
    LazyLoader { id: settings }
    Connections {
        target: Ui
        function onSettingsOpenChanged() {
            if (Ui.settingsOpen) settings.source = "settings/SettingsWindow.qml";
            settings.active = Ui.settingsOpen;
        }
    }

    // Keyboard shortcuts, bound in Kirkshell's Hyprland config
    component Shortcut: GlobalShortcut {
        appid: "kirkshell"
    }

    Shortcut {
        name: "launcher"
        description: "Open the application launcher"
        onPressed: {
            if (Session.locked) return;
            Ui.openFromShortcut("launcher", "left");
        }
    }
    // The Meta key on its own. Hyprland runs that bind when the key comes
    // back up (so Meta+E and friends don't count) and sends it as
    // "released"; take either event, once per tap.
    Shortcut {
        name: "launcher-key"
        description: "Open the application launcher (Meta key)"
        property double last: 0
        function tapped() {
            const now = Date.now();
            if (now - last < 400) return;
            last = now;
            if (Session.locked) return;
            Ui.openFromShortcut("launcher", "left");
        }
        onPressed: tapped()
        onReleased: tapped()
    }
    Shortcut {
        name: "display-settings"
        description: "Open the display settings"
        onPressed: if (!Session.locked) Ui.openSettings("displays")
    }
    Shortcut {
        name: "search"
        description: "Search apps, files and commands"
        onPressed: {
            if (Session.locked) return;
            Ui.openFromShortcut("launcher", "left");
        }
    }
    Shortcut {
        name: "clipboard"
        description: "Show the clipboard history"
        onPressed: if (!Session.locked) Ui.openFromShortcut("clipboard", "right")
    }
    Shortcut {
        name: "notifications"
        description: "Show notifications"
        onPressed: if (!Session.locked) Ui.openFromShortcut("notifications", "right")
    }
    Shortcut {
        name: "logout"
        description: "Show the log out screen"
        onPressed: if (!Session.locked) Session.showLogout("logout")
    }
    Shortcut {
        name: "power-button"
        description: "The power button (as set in Kirkshell Settings > Power)"
        onPressed: Power.powerButton()
    }
    Shortcut { name: "switcher-next"; description: "Switch windows"; onPressed: Switcher.next() }
    Shortcut { name: "switcher-prev"; description: "Switch windows (reverse)"; onPressed: Switcher.previous() }
    // (letting go of Alt does this, so it comes as "released")
    Shortcut { name: "switcher-accept"; description: "Switch to the selected window"; onPressed: Switcher.accept(); onReleased: Switcher.accept() }
    Shortcut { name: "switcher-cancel"; description: "Cancel switching windows"; onPressed: Switcher.cancel() }
    Shortcut { name: "volume-up"; description: "Turn the volume up"; onPressed: Audio.changeVolume(1) }
    Shortcut { name: "volume-down"; description: "Turn the volume down"; onPressed: Audio.changeVolume(-1) }
    Shortcut { name: "volume-mute"; description: "Mute or unmute the speakers"; onPressed: Audio.muteKey() }
    Shortcut { name: "mic-mute"; description: "Mute or unmute the microphone"; onPressed: Audio.micMuteKey() }
    Shortcut { name: "brightness-up"; description: "Make the screen brighter"; onPressed: Brightness.key(1) }
    Shortcut { name: "brightness-down"; description: "Make the screen darker"; onPressed: Brightness.key(-1) }
    Shortcut { name: "keyboard-light-up"; description: "Make the keyboard's light brighter"; onPressed: Brightness.keyboardKey(1) }
    Shortcut { name: "keyboard-light-down"; description: "Make the keyboard's light darker"; onPressed: Brightness.keyboardKey(-1) }
    // (for keys of your own that change the volume with a command)
    Shortcut { name: "osd-volume"; description: "Show the volume"; onPressed: Osd.showVolume() }
    Shortcut { name: "osd-mic"; description: "Show the microphone volume"; onPressed: Osd.showMic() }
    Shortcut { name: "media-play-pause"; description: "Play or pause media"; onPressed: Media.playPause() }
    Shortcut { name: "media-next"; description: "Next track"; onPressed: Media.next() }
    Shortcut { name: "media-previous"; description: "Previous track"; onPressed: Media.previous() }
    Shortcut { name: "media-stop"; description: "Stop media"; onPressed: Media.stop() }

    // Meta+1 ... Meta+9: the apps on the panel, like Plasma
    Variants {
        model: [1, 2, 3, 4, 5, 6, 7, 8, 9]
        Shortcut {
            required property int modelData
            name: "task-" + modelData
            description: "Open or switch to app " + modelData + " on the panel"
            onPressed: {
                const g = Tasks.groups[modelData - 1];
                if (g) Tasks.activateGroup(g);
            }
        }
    }

    // For the kirkshell command (kirkshell launcher, kirkshell lock, ...)
    IpcHandler {
        target: "shell"
        function launcher(): void { Ui.openFromShortcut("launcher", "left"); }
        function search(): void { Ui.openFromShortcut("launcher", "left"); }
        function clipboard(): void { Ui.openFromShortcut("clipboard", "right"); }
        function notifications(): void { Ui.openFromShortcut("notifications", "right"); }
        function closePopups(): void { Ui.close(); }
        // the window overview (Kirkshell's Hyprland config sends where the
        // windows are)
        function overview(): void { Ui.hypr("kirkshell.overview()"); }
        // Alt+Tab, for scripts
        function switcher(): void { Switcher.next(); }
        function switcherAccept(): void { Switcher.accept(); }
        // Any panel pop-up by name: launcher, calendar, volume, network,
        // bluetooth, battery, media, clipboard, notifications
        function toggle(name: string): void { Ui.openFromShortcut(name, name === "launcher" ? "left" : "right"); }
    }

    IpcHandler {
        target: "lock"
        function lock(): void { Session.lock(); }
        function unlock(): void { Session.unlock(); }
        function isLocked(): bool { return Session.locked; }
    }

    IpcHandler {
        target: "session"
        function logout(): void { Session.showLogout("logout"); }
        function shutdown(): void { Session.showLogout("shutdown"); }
        function reboot(): void { Session.showLogout("reboot"); }
    }

    // kirkshell settings [page]: the Kirkshell Settings window
    IpcHandler {
        target: "settings"
        function open(page: string): void { Ui.openSettings(page); }
        function close(): void { Ui.settingsOpen = false; }
    }
    // (the name it had before, for scripts)
    IpcHandler {
        target: "displays"
        function open(): void { Ui.openSettings("displays"); }
        function close(): void { Ui.settingsOpen = false; }
    }

    // kirkus: what it adds to the shell (kirkus/KirkusShell.qml)
    KirkusShell {}

    IpcHandler {
        target: "osd"
        function volume(): void { Osd.showVolume(); }
        function mic(): void { Osd.showMic(); }
        function brightness(percent: int): void {
            Brightness.value = percent / 100;
            Osd.show("brightness", percent / 100, false);
        }
        function keyboard(percent: int): void {
            Brightness.keyboard = percent / 100;
            Osd.show("keyboard", percent / 100, false);
        }
    }
}
