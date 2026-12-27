import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.services

// The wallpaper, the desktop's icons, the panel and its clock. These apply
// straight away.
SettingsPage {
    id: page

    title: "Desktop"
    description: "The wallpaper, the icons on the desktop, the panel and its clock."

    // The screens the icons can be on (and the one chosen, if it is not
    // connected now)
    readonly property var screenOptions: {
        const list = [{ text: "The top-left one", value: "" }];
        let found = Settings.desktopIconsScreen === "";
        for (const s of Quickshell.screens) {
            const key = DesktopFiles.screenKey(s);
            if (key === Settings.desktopIconsScreen || s.name === Settings.desktopIconsScreen) found = true;
            list.push({ text: (s.model !== "" ? s.model + " (" + s.name + ")" : s.name), value: key });
        }
        if (!found) list.push({ text: Settings.desktopIconsScreen + " (not connected)", value: Settings.desktopIconsScreen });
        return list;
    }

    // (a screen saved by its port name shows as the screen)
    readonly property string screenValue: {
        for (const s of Quickshell.screens)
            if (s.name === Settings.desktopIconsScreen) return DesktopFiles.screenKey(s);
        return Settings.desktopIconsScreen;
    }

    readonly property var sizeOptions: {
        const list = [
            { text: "Small", value: 32 },
            { text: "Medium", value: 48 },
            { text: "Large", value: 64 },
            { text: "Huge", value: 96 }
        ];
        if (!list.some(o => o.value === Settings.desktopIconSize))
            list.push({ text: Settings.desktopIconSize + " px", value: Settings.desktopIconSize });
        return list;
    }

    property string message: ""

    // Saved where KDE apps read it (kdeglobals), and they are told
    function setSingleClick(on) {
        Quickshell.execDetached(["sh", "-c",
            'kwriteconfig6 --file kdeglobals --group KDE --key SingleClick --type bool --notify "$1" && ' +
            'dbus-send --session --type=signal /KGlobalSettings org.kde.KGlobalSettings.notifyChange int32:3 int32:0',
            "sh", on ? "true" : "false"]);
    }

    function fileName(path) {
        const parts = String(path).replace(/\/+$/, "").split("/");
        return parts[parts.length - 1] || path;
    }

    // The picture shown now (Overview keeps each screen's)
    readonly property string shownWallpaper: {
        const all = Overview.wallpapers;
        for (const s of Quickshell.screens)
            if (all[s.name]) return all[s.name];
        return "";
    }

    Card {
        SettingRow {
            title: "Wallpaper"
            note: page.message !== "" ? page.message
                : Settings.wallpaper === "" ? "The default" : page.fileName(Settings.wallpaper)
            noteColor: page.message !== "" ? Theme.negative : Theme.textMuted

            ClippingRectangle {
                implicitWidth: 90
                implicitHeight: 56
                Layout.topMargin: 3
                Layout.bottomMargin: 3
                Layout.rightMargin: 6
                radius: Theme.radius
                color: Theme.control

                Image {
                    anchors.fill: parent
                    source: page.shownWallpaper !== "" ? "file://" + page.shownWallpaper : ""
                    sourceSize: Qt.size(360, 224)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }

            KButton {
                text: "Use the Default"
                visible: Settings.wallpaper !== ""
                onClicked: Settings.wallpaper = ""
            }

            KButton {
                text: "Choose…"
                enabled: !chooser.running
                onClicked: {
                    page.message = "";
                    const w = Settings.wallpaper;
                    chooser.startAt = w !== "" ? w : Quickshell.env("HOME") + "/Pictures";
                    chooser.running = true;
                }
            }
        }
    }

    Section {
        title: "Desktop icons"

        Card {
            SwitchRow {
                title: "Show the files in your Desktop folder"
                checked: Settings.desktopIcons
                onToggled: c => Settings.desktopIcons = c
            }

            ChoiceRow {
                title: "Icon size"
                visible: Settings.desktopIcons
                popupLayer: page.popupLayer
                options: page.sizeOptions
                value: Settings.desktopIconSize
                onActivated: v => Settings.desktopIconSize = v
            }

            ChoiceRow {
                title: "Show them on"
                visible: Settings.desktopIcons && page.screenOptions.length > 2
                popupLayer: page.popupLayer
                options: page.screenOptions
                value: page.screenValue
                onActivated: v => Settings.desktopIconsScreen = v
            }

            ChoiceRow {
                title: "Clicking a file"
                note: AppLook.qt6ct ? "On the desktop. Dolphin and other KDE apps open files with a double-click when Plasma isn't installed."
                                    : "On the desktop, in Dolphin and in other KDE apps."
                popupLayer: page.popupLayer
                options: [
                    { text: "Selects it (double-click to open it)", value: false },
                    { text: "Opens it", value: true }
                ]
                value: Theme.value("KDE", "SingleClick", "false") === "true"
                onActivated: v => page.setSingleClick(v)
            }
        }
    }

    Section {
        title: "Panel"

        Card {
            SwitchRow {
                title: "Floating panel"
                note: "A little away from the screen's edge, with rounded corners."
                checked: Settings.floatingPanel
                onToggled: c => Settings.floatingPanel = c
            }

            SliderRow {
                title: "Height"
                from: 32
                to: 72
                step: 2
                value: Settings.panelHeight
                valueText: Math.round(value) + " px"
                onMoved: v => Settings.panelHeight = Math.round(v)
            }

            ChoiceRow {
                title: "Apps"
                popupLayer: page.popupLayer
                options: [
                    { text: "Next to the launcher", value: false },
                    { text: "In the middle", value: true }
                ]
                value: Settings.centerApps
                onActivated: v => Settings.centerApps = v
            }

            SwitchRow {
                title: "Show Desktop button"
                note: "At the right end of the panel. Meta+D shows the desktop too."
                checked: Settings.showDesktopButton
                onToggled: c => Settings.showDesktopButton = c
            }
        }
    }

    Section {
        title: "Clock"

        Card {
            SwitchRow {
                title: "Show the date"
                checked: Settings.showDate
                onToggled: c => Settings.showDate = c
            }

            SwitchRow {
                title: "Show seconds"
                note: "For a 12- or 24-hour clock, see Date & Time."
                checked: Settings.showSeconds
                onToggled: c => Settings.showSeconds = c
            }
        }
    }

    // A file chooser in its own window: KDE's if kdialog is installed
    Process {
        id: chooser

        property string startAt: ""

        command: ["sh", "-c",
            'if command -v kdialog >/dev/null 2>&1; then ' +
            'exec kdialog --title "Choose a wallpaper" --getopenfilename "$1" "image/png image/jpeg image/webp image/avif image/bmp image/gif"; ' +
            'elif command -v zenity >/dev/null 2>&1; then ' +
            'exec zenity --file-selection --title="Choose a wallpaper" --filename="$1" --file-filter="Pictures | *.png *.jpg *.jpeg *.webp *.avif *.bmp *.gif"; ' +
            'else exit 127; fi', "sh", startAt]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.trim();
                if (path !== "") Settings.wallpaper = path;
            }
        }
        onExited: code => {
            if (code === 127) page.message = "Choosing a picture needs kdialog (sudo pacman -S kdialog).";
        }
    }
}
