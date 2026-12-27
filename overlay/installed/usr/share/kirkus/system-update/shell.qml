//@ pragma AppId kirkus-auto-update
//@ pragma Env QS_NO_RELOAD_POPUP=1

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.common
import qs.settings
import qs.kirkus as K

// System Update, kirki's update window, for where Kirkshell Settings can't show its Updates page: in Plasma, or
// while an account uses its own newer copy of Kirkshell (kirk-system-update chooses). The pages are the same ones,
// kirki's Kirkshell's: "common", "settings" and "kirkus" here are links to its folders, and kirkshell/check.sh opens
// this window. What they show comes from backend.py.
ShellRoot {
    id: root

    // (an update puts new files in these folders: a window that's open keeps the ones it started with)
    settings.watchFiles: false

    // Its pages (kirk-system-update PAGE opens it at another): Versions and History are part of Updates
    readonly property var pages: ["updates", "versions", "history"]

    function showPage(name) {
        if (pages.indexOf(name) >= 0) Ui.settingsPage = name;
    }
    Component.onCompleted: {
        Ui.settingsPage = "updates";
        showPage(Quickshell.env("KIRK_PAGE"));
    }

    // Opened again while it's open: to the front
    readonly property var own: Hyprland.toplevels.values.find(t => t.title === win.title) ?? null
    function show() {
        if (own && Quickshell.env("KIRKSHELL_DIR")) {
            Hyprland.dispatch("kirkshell.activate('0x" + String(own.address).replace(/^0x/, "") + "')");
        } else {
            win.visible = false;
            win.visible = true;
        }
    }

    IpcHandler {
        target: "window"
        function open(page: string): void {
            root.showPage(page);
            root.show();
        }
    }

    FloatingWindow {
        id: win

        title: "System Update"
        color: Theme.window
        implicitWidth: 860
        implicitHeight: 620
        minimumSize: Qt.size(620, 440)

        onClosed: Qt.quit()

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // kirki's name and version, over its pages
            ColumnLayout {
                Layout.fillHeight: true
                Layout.preferredWidth: 190
                Layout.maximumWidth: 190
                Layout.margins: 10
                Layout.topMargin: 12
                spacing: 1

                RowLayout {
                    Layout.leftMargin: 6
                    Layout.bottomMargin: 14
                    spacing: 11

                    Image {
                        source: "file:///usr/share/icons/hicolor/scalable/apps/kirkus-logo.svg"
                        sourceSize: Qt.size(36 * Screen.devicePixelRatio, 36 * Screen.devicePixelRatio)
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                    }
                    ColumnLayout {
                        spacing: 0

                        KText {
                            text: "kirki"
                            font.pointSize: Theme.fontSize + 1
                            font.weight: Font.DemiBold
                        }
                        KText {
                            visible: text !== ""
                            text: K.Kirkus.version
                            color: Theme.textMuted
                            font.pointSize: Theme.smallFontSize
                        }
                    }
                }

                SidebarEntry {
                    name: "Updates"
                    icon: "refresh-cw"
                    selected: true
                    onClicked: Ui.settingsPage = "updates"
                }

                Item { Layout.fillHeight: true }

                SidebarEntry {
                    name: "Help"
                    icon: "external-link"
                    onClicked: Quickshell.execDetached(["xdg-open", K.Kirkus.computer.now ? K.Kirkus.computer.now.guide
                                                        : "https://github.com/goseahawk/kirkus/blob/main/UPDATING.md"])
                }
            }

            // The page, on a panel of its own
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.rightMargin: 8
                Layout.bottomMargin: 8
                Layout.topMargin: 2
                radius: Theme.cardRadius
                color: Theme.page

                StackLayout {
                    anchors.fill: parent
                    currentIndex: Math.max(0, root.pages.indexOf(Ui.settingsPage))

                    K.UpdatesPage {
                        popupLayer: dropLayer
                    }
                    K.VersionsPage {
                        popupLayer: dropLayer
                    }
                    K.HistoryPage {
                        popupLayer: dropLayer
                    }
                }
            }
        }

        DropDownLayer {
            id: dropLayer
        }
    }

    // A page's name in the list, as in Kirkshell Settings
    component SidebarEntry: Item {
        id: entry

        property string name: ""
        property string icon: ""
        property bool selected: false
        signal clicked

        Layout.fillWidth: true
        implicitHeight: 31

        HoverRect {
            anchors.fill: parent
            hovered: entryMouse.containsMouse
            pressed: entryMouse.pressed
            checked: entry.selected
        }
        LineIcon {
            id: entryIcon
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            name: entry.icon
            size: 16
            color: entry.selected ? Theme.accentWords : Theme.mix(Theme.text, Theme.window, 0.25)
        }
        KText {
            anchors.left: entryIcon.right
            anchors.leftMargin: 11
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            text: entry.name
            font.weight: entry.selected ? Font.Medium : Font.Normal
        }
        MouseArea {
            id: entryMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: entry.clicked()
        }
    }
}
