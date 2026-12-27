import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.services

// Apps that start when you log in (services/Autostart.qml): on or off,
// adding one from the apps list, removing one you added.
SettingsPage {
    id: page

    title: "Startup Apps"
    description: "Apps that start by themselves when you log in."

    // the app picked to add (its desktop file)
    property string picked: ""

    onShown: Autostart.load()

    Section {
        visible: Autostart.loaded
        title: "When you log in"
        note: Autostart.entries.length === 0 ? "No apps start by themselves." : ""

        ListBox {
            id: list
            visible: Autostart.entries.length > 0

            Repeater {
                model: Autostart.entries

                Item {
                    id: row

                    required property var modelData
                    required property int index

                    width: list.rowWidth
                    height: 52

                    RowLine { first: row.index === 0 }

                    KIcon {
                        id: icon
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        name: row.modelData.icon
                        fallback: "application-x-executable"
                        implicitSize: 28
                    }

                    Column {
                        anchors.left: icon.right
                        anchors.leftMargin: 10
                        anchors.right: controls.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter

                        KText {
                            width: parent.width
                            text: row.modelData.name
                        }
                        KText {
                            width: parent.width
                            visible: text !== ""
                            text: row.modelData.missing ? "Its app is not installed." : row.modelData.comment
                            color: row.modelData.missing ? Theme.negative : Theme.textMuted
                            font.pointSize: Theme.smallFontSize
                        }
                    }

                    Row {
                        id: controls
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        KButton {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: row.modelData.own
                            text: "Remove"
                            enabled: !Autostart.busy
                            onClicked: Autostart.remove(row.modelData)
                        }
                        KSwitch {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !row.modelData.missing
                            enabled: !Autostart.busy
                            checked: row.modelData.on
                            onToggled: c => Autostart.setOn(row.modelData, c)
                        }
                    }
                }
            }
        }
    }

    Section {
        visible: Autostart.loaded
        title: "Add an app"

        Card {
            SettingRow {
                title: "Another app"
                note: "Changes take effect the next time you log in."

                KComboBox {
                    popupLayer: page.popupLayer
                    value: page.picked
                    options: {
                        const there = Autostart.entries.filter(e => e.on).map(e => e.id);
                        const list = [{ text: "Choose an app…", value: "" }];
                        for (const e of Apps.all) {
                            const file = Apps.fileOf(e);
                            if (file === "" || there.indexOf(file.split("/").pop()) >= 0) continue;
                            list.push({ text: e.name, value: file, icon: e.icon, appIcon: true, keywords: e.genericName || "" });
                        }
                        return list;
                    }
                    onActivated: v => page.picked = v
                }
                KButton {
                    text: "Add"
                    primary: page.picked !== ""
                    enabled: page.picked !== "" && !Autostart.busy
                    onClicked: {
                        Autostart.add(page.picked);
                        page.picked = "";
                    }
                }
            }
        }
    }

    Note {
        Layout.leftMargin: 4
        visible: Autostart.error !== ""
        text: Autostart.error
        color: Theme.negative
    }

    Note {
        Layout.leftMargin: 4
        text: "Apps that stay in the tray often have a setting of their own for starting at login too."
    }
}
