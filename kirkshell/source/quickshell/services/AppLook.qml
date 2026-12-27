pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import "kconfig.js" as KConfig

// How Qt and KDE apps look when Plasma's part for them (plasma-integration)
// isn't installed. kirkshell-start then has Qt apps use qt6ct, and this
// gives qt6ct the colors, fonts and icons from Kirkshell Settings >
// Appearance; KDE apps also get the colors as a color scheme named
// Kirkshell. Kept up to date whenever kdeglobals changes.
Singleton {
    id: root

    readonly property bool qt6ct: Quickshell.env("QT_QPA_PLATFORMTHEME") === "qt6ct"
    readonly property string colorsFile: Theme.configHome + "/qt6ct/colors/Kirkshell.conf"

    // Called once the shell has started
    function start() {
        update.restart();
    }

    Connections {
        target: Theme
        function onSchemeChanged() { update.restart(); }
    }

    Timer {
        id: update
        interval: 500
        onTriggered: root.sync()
    }

    property bool busy: false
    property bool again: false

    function sync() {
        if (busy) {
            again = true;
            return;
        }
        busy = true;
        reader.running = true;
    }

    function finish() {
        busy = false;
        if (again) {
            again = false;
            sync();
        }
    }

    // kdeglobals (the system's, then yours), what was written last time,
    // Konsole's settings, and "pair" if there are Kirkus icons for light and
    // dark (your own, or the system's, where a Kirkus computer has them)
    Process {
        id: reader
        command: ["bash", "-c", KConfig.READ +
            'for f in /etc/xdg/kdeglobals "$c/kdeglobals" "$c/qt6ct/qt6ct.conf" "$c/qt6ct/colors/Kirkshell.conf" ' +
            '"$d/color-schemes/Kirkshell.colors" "$c/konsolerc"; do show "$f"; printf "\\036"; done; ' +
            'icons() { local dir; for dir in "${dirs[@]}"; do [ -d "$dir/icons/$1" ] && return; done; return 1; }; ' +
            'icons kirkus && icons kirkus-light && printf pair']
        stdout: StdioCollector {
            onStreamFinished: root.compare(text)
        }
    }

    function compare(text) {
        const parts = text.split("\x1e");
        if (parts.length < 7) {
            finish();
            return;
        }
        const uiScheme = KConfig.entry(KConfig.read(parts[1]).UiSettings, "ColorScheme") || "";
        if (!qt6ct) {
            // Plasma's part is there again: KDE apps take the colors from it
            if (uiScheme === "Kirkshell") write(["", "", "unset", "", ""]);
            else finish();
            return;
        }
        const globals = parts[0] + "\n" + parts[1];
        const g = KConfig.read(globals);
        const colors = KConfig.qt6ctColors(globals);
        const scheme = "# Written by Kirkshell from your colors, for KDE apps (Kirkshell Settings > Appearance)\n" +
                       KConfig.currentScheme(globals, "Kirkshell");
        const icons = iconTheme(g, parts[6] === "pair");
        const conf = KConfig.qt6ctConfig(parts[2], {
            colors: colorsFile,
            icons: icons,
            font: KConfig.entry(g.General, "font") || "Google Sans,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1",
            fixed: KConfig.entry(g.General, "fixed") || "Hack,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1",
        });
        // qt6ct reads its files again when qt6ct.conf is put in place, so
        // that goes last, and also when only the colors changed
        const colorsChanged = colors !== parts[3];
        // (Conflux for another accent color, "...-9b6ef3", has the same icons
        // but for the folders, and the shell has shown the new ones already)
        const before = KConfig.entry(KConfig.read(parts[2]).Appearance, "icon_theme") || "";
        const kind = name => name.replace(/-[0-9a-f]{6}$/, "");
        writer.newTheme = before !== icons;
        writer.newIcons = kind(before) !== kind(icons);
        const args = [colorsChanged ? colors : "",
                      scheme !== parts[4] ? scheme : "",
                      uiScheme !== "Kirkshell" ? "set" : "",
                      colorsChanged || conf !== parts[2] ? conf : "",
                      KConfig.konsoleFix(parts[5])];
        if (args.every(a => a === "")) finish();
        else write(args);
    }

    // Breeze's plain icons are drawn for light colors, and only Plasma
    // recolors them, so dark colors get Breeze Dark (and light ones Breeze)
    function iconTheme(g, pair) {
        const theme = KConfig.entry(g.Icons, "Theme") || "breeze";
        const c = KConfig.color(KConfig.entry(g["Colors:Window"], "BackgroundNormal")) || KConfig.color("239,240,241");
        const dark = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b < 128;
        if (theme === "breeze" && dark) return "breeze-dark";
        if (theme === "breeze-dark" && !dark) return "breeze";
        if (theme === "kirkus" && !dark && pair) return "kirkus-light";
        if (theme === "kirkus-light" && dark && pair) return "kirkus";
        return theme;
    }

    // [qt6ct colors, KDE color scheme, "set" or "unset" the scheme KDE apps
    // use, qt6ct.conf, what konsoleFix() says], each written next to its file
    // and then put in its place; "" leaves one as it is
    function write(args) {
        writer.confWritten = args[3] !== "";
        writer.command = ["sh", "-c",
            'c="${XDG_CONFIG_HOME:-$HOME/.config}"; d="${XDG_DATA_HOME:-$HOME/.local/share}"; ' +
            'w() { mkdir -p "${1%/*}" && f=$(readlink -f "$1") && printf "%s" "$2" > "$f.kirkshell" && mv -f "$f.kirkshell" "$f"; }; ' +
            'if [ -n "$1" ]; then w "$c/qt6ct/colors/Kirkshell.conf" "$1" || exit 1; fi; ' +
            'if [ -n "$2" ]; then w "$d/color-schemes/Kirkshell.colors" "$2" || exit 1; fi; ' +
            'if [ "$3" = set ]; then kwriteconfig6 --file kdeglobals --group UiSettings --key ColorScheme Kirkshell || exit 1; fi; ' +
            'if [ "$3" = unset ]; then kwriteconfig6 --file kdeglobals --group UiSettings --key ColorScheme --delete; fi; ' +
            'case $5 in clear) kwriteconfig6 --file konsolerc --group UiSettings --key ColorScheme --delete ;; ' +
            'done) kwriteconfig6 --file konsolerc --group General --key ConfigVersion 1 ;; esac; ' +
            'if [ -n "$4" ]; then w "$c/qt6ct/qt6ct.conf" "$4" || exit 1; fi',
            "sh"].concat(args);
        writer.running = true;
    }

    Process {
        id: writer
        property bool confWritten: false
        property bool newTheme: false
        property bool newIcons: false
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "") console.warn("AppLook:", text.trim())
        }
        onExited: code => {
            if (code === 0 && confWritten) {
                if (newTheme) redraw.tellApps = true;
                if (newIcons) redraw.icons = true;
                redraw.restart();
            }
            root.finish();
        }
    }

    // qt6ct gives the shell and apps the new icon theme 3 seconds after
    // qt6ct.conf changed. Then the shell's icons are drawn again, and KDE
    // apps, which ask Qt for the theme's name, are told to load it
    Timer {
        id: redraw
        property bool tellApps: false
        property bool icons: false
        interval: 4000
        onTriggered: {
            if (icons || Theme.iconsBehind) Theme.redrawIcons();
            icons = false;
            if (tellApps) Quickshell.execDetached(["sh", "-c", Appearance.iconScript]);
            tellApps = false;
        }
    }
}
