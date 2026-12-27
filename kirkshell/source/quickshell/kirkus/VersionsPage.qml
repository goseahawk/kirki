import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.settings

// Versions, a part of Updates: the versions of kirki, with what's new in each. (Switching to one, as on kirkus,
// needs Arch's old packages, which nobody keeps for ARM. So page.arch is always true here, and snapshots are the
// way back.)
SettingsPage {
    id: page

    readonly property var computer: Kirkus.computer
    readonly property var now: computer.now
    readonly property bool ready: now !== null
    readonly property bool arch: ready && now.arch
    readonly property bool waiting: !ready || now.busy || now.asking !== "" || Kirkus.fleeting

    title: "Versions"
    back: "updates"
    backName: "Updates"
    description: "What's new in each version of kirki. The system software comes straight from Arch Linux ARM, always the newest."

    onShown: {
        computer.use(page);
        computer.ask("days");
    }
    Component.onDestruction: computer.leave(page)

    // An update to one of them was asked for: how it goes is on Updates
    function started() {
        Ui.settingsPage = "updates";
    }

    // a.b.c.d as a number, to tell the newer one
    function order(version) {
        return version.split(".").concat("0").slice(0, 4).reduce((n, part) => n * 1000 + parseInt(part), 0);
    }

    function switchTo(version) {
        const back = order(version) < order(now.version);
        question.ask({
            title: back ? `Go back to kirki ${version}?` : `Install kirki ${version}?`,
            text: back ? `Your computer gets kirki ${version} and the system software that came with it. Your files, settings and apps from Discover stay as they are.`
                         + `\n\nkirki won't install ${now.version} again by itself; it waits for the next version. It takes a few minutes, then you restart.`
                       : "Your computer gets this version and the system software that came with it. It takes a few minutes, then you restart.",
            yes: back ? "Go Back" : "Install",
            run: () => {
                computer.ask("goto", { version: version });
                page.started();
            }
        });
    }

    // ---- Going back
    Card {
        visible: page.arch || (page.ready && (page.now.previous !== "" || page.now.snapshots))

        SettingRow {
            visible: page.arch
            note: "kirki can't go back to an earlier version by itself: Arch Linux ARM only has its newest software."
                  + (page.ready && page.now.snapshots ? " If something stops working after an update, restore a snapshot." : "")
        }
        SettingRow {
            visible: page.ready && page.now.previous !== ""
            title: page.ready ? `Go back to kirki ${page.now.previous}` : ""
            note: "The version you had before, if something stopped working after an update. kirki waits for the next version before it updates by itself again."

            KButton {
                text: "Go Back…"
                enabled: !page.waiting
                onClicked: if (enabled) page.switchTo(page.now.previous)
            }
        }
        SettingRow {
            visible: page.ready && page.now.snapshots
            title: "Snapshots"
            note: "Put the whole system back as it was before an update. The boot menu can start them too."

            // (in Kirkshell Settings, its Snapshots page; in System Update's own window, Timeshift)
            KButton {
                text: Ui.settingsOpen ? "Show Snapshots" : "Open Timeshift"
                onClicked: {
                    if (Ui.settingsOpen) Ui.settingsPage = "snapshots";
                    else Quickshell.execDetached(["timeshift-launcher"]);
                }
            }
        }
    }

    // ---- All of them
    Section {
        title: "All versions"
        note: page.computer.versions.length > 0 ? "Click one to see what's in it."
            : page.computer.card.name === "offline" ? "They couldn't be loaded. Check that you're connected to the internet."
            : "Loading…"

        ListBox {
            id: list
            visible: page.computer.versions.length > 0

            Repeater {
                model: page.computer.versions

                Item {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool open: page.computer.openVersion === modelData.version

                    width: list.rowWidth
                    height: column.implicitHeight + 16

                    RowLine { first: row.index === 0 }
                    HoverRect {
                        anchors.fill: parent
                        anchors.margins: 2
                        hovered: rowMouse.containsMouse
                        pressed: rowMouse.pressed
                    }
                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: page.computer.openVersion = row.open ? "" : row.modelData.version
                    }

                    ColumnLayout {
                        id: column
                        x: 10
                        y: 8
                        width: parent.width - 20
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                KText {
                                    Layout.fillWidth: true
                                    text: "kirki " + row.modelData.version + (row.modelData.here ? "  ·  This computer"
                                                                             : row.modelData.newest ? "  ·  Newest" : "")
                                    font.weight: row.modelData.here ? Font.DemiBold : Font.Normal
                                }
                                KText {
                                    Layout.fillWidth: true
                                    text: row.modelData.published
                                          + (row.modelData.software ? "  ·  System software from " + row.modelData.software : "")
                                    color: Theme.textMuted
                                    font.pointSize: Theme.smallFontSize
                                }
                            }
                            LineIcon {
                                name: row.open ? "chevron-up" : "chevron-down"
                                size: 16
                                color: Theme.textMuted
                            }
                        }

                        // what's in it, and switching to it
                        ColumnLayout {
                            visible: row.open
                            Layout.fillWidth: true
                            Layout.bottomMargin: 4
                            spacing: 10

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 7

                                Repeater {
                                    model: row.modelData.notes.length > 0 ? row.modelData.notes
                                         : [{ text: "There are no notes for this version.", point: false }]

                                    KText {
                                        id: note
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.leftMargin: modelData.point ? 16 : 0
                                        text: modelData.text
                                        textFormat: Text.StyledText
                                        wrapMode: Text.WordWrap
                                        elide: Text.ElideNone
                                        verticalAlignment: Text.AlignTop
                                        linkColor: Theme.accentWords
                                        onLinkActivated: link => Quickshell.execDetached(["xdg-open", link])

                                        KText {
                                            visible: note.modelData.point
                                            x: -13
                                            text: "•"
                                        }
                                    }
                                }
                            }
                            Note {
                                visible: !row.modelData.here && !row.modelData.update && !page.arch && row.modelData.whyNot !== ""
                                text: row.modelData.whyNot
                            }
                            KButton {
                                visible: row.modelData.update
                                text: "Update Now"
                                primary: true
                                enabled: !page.waiting
                                onClicked: if (enabled) {
                                    page.computer.ask("update");
                                    page.started();
                                }
                            }
                            KButton {
                                visible: !row.modelData.here && !row.modelData.update && !page.arch && row.modelData.software !== ""
                                text: "Switch to This Version…"
                                enabled: !page.waiting
                                onClicked: if (enabled) page.switchTo(row.modelData.version)
                            }
                        }
                    }
                }
            }
        }
    }

    Question {
        id: question
    }
}
