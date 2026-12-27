import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.services

// Printers (services/Printers.qml): the ones you have and the ones found on
// the network or over USB, which one is the default, test pages, what is
// printing, and setting printing up on a computer without it.
SettingsPage {
    id: page

    title: "Printers"
    description: "Printers on your network or plugged into this computer, and what is printing."

    // The printer whose buttons are shown, and the one about to be removed
    property string openPrinter: ""
    property string removing: ""

    Binding {
        target: Printers
        property: "watching"
        value: page.visible && Ui.settingsOpen
    }
    onVisibleChanged: if (!visible) {
        removing = "";
        Printers.message = "";
    }

    // ---- No printing system yet
    Card {
        visible: Printers.loaded && !Printers.running

        SettingRow {
            title: Printers.installed ? "The printing system is turned off" : "Printing isn't set up on this computer yet"
            note: Printers.busy ? "Setting up printing… (this takes a moment)"
                : (Printers.installed ? "Turning it on" : "Setting it up installs the printing system (CUPS) and turns it on, which")
                  + " asks for an administrator's password. Printers on your network and USB printers are then found by themselves."

            KButton {
                text: Printers.installed ? "Turn On Printing" : "Set Up Printing"
                primary: true
                enabled: !Printers.busy
                onClicked: Printers.setUp()
            }
        }
    }

    // ---- Printers
    Section {
        visible: Printers.running
        title: "Printers"
        note: Printers.printers.length > 0 ? "Click a printer for more."
            : "No printers found. Turn the printer on and connect it to the same network as this computer, or plug it in with USB: it shows up here by itself after a moment."

        ListBox {
            id: list
            visible: Printers.printers.length > 0

            Repeater {
                model: Printers.printers

                Item {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool isDefault: modelData.name === Printers.defaultName
                    readonly property bool open: page.openPrinter === modelData.name
                    readonly property bool asking: page.removing === modelData.name
                    readonly property bool stopped: !modelData.network && (modelData.state === 5 || !modelData.accepting)

                    width: list.rowWidth
                    height: col.implicitHeight + 16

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
                        onClicked: {
                            page.removing = "";
                            page.openPrinter = row.open ? "" : row.modelData.name;
                        }
                    }

                    ColumnLayout {
                        id: col
                        x: 10
                        y: 8
                        width: parent.width - 20
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            LineIcon {
                                name: "printer"
                                Layout.alignment: Qt.AlignVCenter
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                KText {
                                    Layout.fillWidth: true
                                    text: row.modelData.text + (row.isDefault ? "  ·  Default" : "")
                                    font.weight: row.isDefault ? Font.DemiBold : Font.Normal
                                }
                                KText {
                                    Layout.fillWidth: true
                                    text: row.modelData.status + (row.modelData.location !== "" ? "  ·  " + row.modelData.location : "")
                                    color: row.stopped ? Theme.negative : Theme.textMuted
                                    font.pointSize: Theme.smallFontSize
                                }
                            }

                            LineIcon {
                                name: row.open ? "chevron-up" : "chevron-down"
                                size: 16
                                color: Theme.textMuted
                            }
                        }

                        // details and buttons
                        ColumnLayout {
                            visible: row.open
                            Layout.leftMargin: 38
                            Layout.fillWidth: true
                            spacing: 8

                            KText {
                                Layout.fillWidth: true
                                visible: row.modelData.model !== ""
                                text: row.modelData.model
                                color: Theme.textMuted
                                font.pointSize: Theme.smallFontSize
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 6

                                KButton {
                                    visible: !row.isDefault
                                    text: "Make Default"
                                    enabled: !Printers.busy
                                    onClicked: Printers.setDefault(row.modelData)
                                }
                                KButton {
                                    text: "Print Test Page"
                                    enabled: !Printers.busy
                                    onClicked: Printers.testPage(row.modelData)
                                }
                                KButton {
                                    visible: row.stopped
                                    text: "Resume"
                                    enabled: !Printers.busy
                                    onClicked: Printers.resume(row.modelData)
                                }
                                KButton {
                                    visible: row.modelData.network
                                    text: "Add Printer"
                                    enabled: !Printers.busy
                                    onClicked: Printers.add(row.modelData)
                                }
                                KButton {
                                    visible: !row.modelData.network
                                    text: row.asking ? "Remove It?" : "Remove"
                                    primary: row.asking
                                    enabled: !Printers.busy
                                    onClicked: {
                                        if (!row.asking) {
                                            page.removing = row.modelData.name;
                                            return;
                                        }
                                        page.removing = "";
                                        Printers.remove(row.modelData);
                                    }
                                }
                            }
                            Note {
                                visible: row.modelData.network
                                text: "Apps can print to it as it is. Once added, it stays in the list while it is off."
                            }
                        }
                    }
                }
            }
        }

        Note {
            visible: Printers.busy && Printers.running
            text: "Working…"
        }
        Note {
            visible: Printers.message !== ""
            text: Printers.message
        }
    }

    Note {
        Layout.leftMargin: 4
        visible: Printers.error !== ""
        text: Printers.error
        color: Theme.negative
    }

    // ---- What is printing
    Section {
        visible: Printers.running && Printers.jobs.length > 0
        title: "Printing now"

        ListBox {
            id: jobList

            Repeater {
                model: Printers.jobs

                Item {
                    id: jobRow

                    required property var modelData
                    required property int index

                    width: jobList.rowWidth
                    height: 48

                    RowLine { first: jobRow.index === 0 }

                    LineIcon {
                        id: jobIcon
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        name: "file-text"
                        size: 22
                    }
                    Column {
                        anchors.left: jobIcon.right
                        anchors.leftMargin: 10
                        anchors.right: cancelButton.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter

                        KText {
                            width: parent.width
                            text: "Job " + jobRow.modelData.number + " on " + jobRow.modelData.printerText
                        }
                        KText {
                            width: parent.width
                            text: jobRow.modelData.owner + "  ·  " + jobRow.modelData.when
                            color: Theme.textMuted
                            font.pointSize: Theme.smallFontSize
                        }
                    }
                    KButton {
                        id: cancelButton
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Cancel"
                        enabled: !Printers.busy
                        onClicked: Printers.cancel(jobRow.modelData)
                    }
                }
            }
        }
    }

    // ---- Printers that need a driver
    Section {
        visible: Printers.running
        title: "Other printers"
        note: "Most printers from the last ten years work by themselves. An older one that needs a driver is added on the printing system's own page, in your web browser (sign in there with your user name and password)."

        KButton {
            text: "Other Printers…"
            icon: "globe"
            onClicked: Printers.openWebPage()
        }
    }
}
