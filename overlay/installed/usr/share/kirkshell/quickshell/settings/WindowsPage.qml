import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.common
import qs.services

// How windows open, their title bars and the virtual desktops. Hyprland
// reads these when its settings load, so it reloads them after a change.
SettingsPage {
    id: page

    title: "Windows"
    description: "How windows open, their title bars and the virtual desktops."

    readonly property string tool: Quickshell.shellDir + "/../bin/kirkshell-titlebars"

    // Apps given a title bar, or none, against what they ask for
    readonly property var exceptions: {
        Settings.noTitleBar; Settings.withTitleBar;
        return TitleBars.exceptions();
    }
    // "": not known yet; "ready", "missing", "building" (by this page),
    // "settingUp" (in the background, after a Hyprland update), "failed"
    property string titleBars: ""
    property string buildOutput: ""

    Process {
        id: statusCheck
        command: [page.tool, "status", "titlebars"]
        onExited: code => {
            if (page.titleBars !== "building")
                page.titleBars = code === 0 ? "ready" : code === 3 ? "settingUp" : "missing";
        }
    }

    // Being set up in the background: look again until it's done
    Timer {
        interval: 3000
        repeat: true
        running: page.visible && page.titleBars === "settingUp"
        onTriggered: if (!statusCheck.running) statusCheck.running = true
    }

    Process {
        id: builder
        command: [page.tool, "build", "titlebars"]
        environment: ({ QUIET: "1" })
        stdout: StdioCollector { id: buildOut }
        stderr: StdioCollector { id: buildErr }
        onExited: code => {
            if (code === 0) {
                page.titleBars = "ready";
                Session.reloadHyprland();
            } else {
                page.titleBars = "failed";
                page.buildOutput = (buildErr.text + "\n" + buildOut.text).trim().split("\n").slice(0, 3).join("\n");
            }
        }
    }

    function buildTitleBars() {
        if (builder.running) return;
        titleBars = "building";
        buildOutput = "";
        builder.running = true;
    }

    onVisibleChanged: if (visible && !builder.running) statusCheck.running = true
    Component.onCompleted: statusCheck.running = true

    Card {
        ChoiceRow {
            title: "New windows"
            note: "Windows already open stay as they are. Meta+T floats or tiles one."
            popupLayer: page.popupLayer
            options: [
                { text: "Float", value: false },
                { text: "Tile side by side", value: true }
            ]
            value: Settings.tiling
            onActivated: v => {
                if (v === Settings.tiling) return;
                Settings.tiling = v;
                Session.reloadHyprland();
            }
        }

        SwitchRow {
            title: "Gap around maximized windows"
            note: "They float a little way in from the edges, like the panel."
            checked: Settings.floatingMaximized
            onToggled: c => {
                Settings.floatingMaximized = c;
                Session.reloadHyprland();
            }
        }

        SwitchRow {
            title: "Minimize animation"
            note: "Windows go into their icon on the panel, and come back out of it."
            checked: Settings.animateMinimize
            onToggled: c => Settings.animateMinimize = c
        }

        SwitchRow {
            title: "Outline in the accent color"
            note: "Around the window you are using, instead of a faint line."
            checked: Settings.accentBorder
            onToggled: c => {
                Settings.accentBorder = c;
                Session.reloadHyprland();
            }
        }
    }

    Section {
        title: "Title bars"

        Card {
            SwitchRow {
                title: "Minimize, maximize and close buttons"
                note: "Apps that draw their own title bar, as Firefox and Chrome do, get no second one. To change that for an app, right-click it on the panel and click Show Title Bar."
                checked: Settings.titleBars
                onToggled: c => {
                    Settings.titleBars = c;
                    if (c && page.titleBars !== "ready") page.buildTitleBars();
                    else Session.reloadHyprland();
                }
            }

            SettingRow {
                visible: Settings.titleBars && page.titleBars !== "" && page.titleBars !== "ready"
                note: page.titleBars === "building" || page.titleBars === "settingUp" ? "Setting up the title bars. This takes a minute or two…"
                      : page.titleBars === "failed" ? "The title bars could not be set up:\n" + page.buildOutput
                      : "The title bars are not set up for the installed version of Hyprland yet."
                noteColor: page.titleBars === "failed" ? Theme.negative : Theme.textMuted

                KButton {
                    visible: page.titleBars === "missing" || page.titleBars === "failed"
                    text: page.titleBars === "failed" ? "Try Again" : "Set Them Up"
                    onClicked: page.buildTitleBars()
                }
            }

            SettingRow {
                visible: Settings.titleBars && page.exceptions.length > 0
                title: "Changed for"
                note: "Click one to go back to what the app asks for."
                below: true

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: page.exceptions

                        IconButton {
                            required property var modelData

                            flat: false
                            icon: modelData.icon
                            appIcon: true
                            iconSize: 18
                            text: modelData.name + (modelData.titleBar ? ": title bar" : ": no title bar")
                            endIcon: "x"
                            tooltip: "Go back to what " + modelData.name + " asks for"
                            onClicked: TitleBars.clearException(modelData.app)
                        }
                    }
                }
            }
        }
    }

    Section {
        title: "Virtual desktops"

        Card {
            SettingRow {
                title: "Desktops"
                note: {
                    const n = Settings.desktops;
                    if (n < 2) return "With more than one, keep windows apart and switch between them.";
                    return "Switch with Ctrl+F1 " + (n > 2 ? "to F" : "and F") + Math.min(n, 4)
                           + ", Ctrl+Meta+arrows, or by swiping three fingers sideways.";
                }

                // fewer, how many, more
                Rectangle {
                    implicitWidth: 104
                    implicitHeight: 34
                    radius: Theme.radius
                    color: Theme.control

                    IconButton {
                        id: fewer
                        anchors.left: parent.left
                        width: 34
                        height: 34
                        icon: "minus"
                        iconSize: 16
                        tooltip: "Fewer desktops"
                        enabled: Settings.desktops > 1
                        opacity: enabled ? 1 : 0.4
                        onClicked: {
                            Settings.desktops = Math.max(1, Settings.desktops - 1);
                            Session.reloadHyprland();
                        }
                    }
                    KText {
                        anchors.centerIn: parent
                        text: Settings.desktops
                        font.weight: Font.Medium
                    }
                    IconButton {
                        anchors.right: parent.right
                        width: 34
                        height: 34
                        icon: "plus"
                        iconSize: 16
                        tooltip: "More desktops"
                        enabled: Settings.desktops < 20
                        opacity: enabled ? 1 : 0.4
                        onClicked: {
                            Settings.desktops = Math.min(20, Settings.desktops + 1);
                            Session.reloadHyprland();
                        }
                    }
                }
            }
        }
    }
}
