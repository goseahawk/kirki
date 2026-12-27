import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.services

// The apps that open web links, folders and each kind of file, and the
// terminal. The same settings as Plasma's Default Applications page; they
// apply straight away.
SettingsPage {
    id: page

    title: "Default Apps"
    description: "The apps that open web links, folders and files, and your terminal."

    readonly property string other: "\u0001other"

    // (apps may have been installed since)
    onShown: DefaultApps.refresh()

    Card {
        Repeater {
            model: DefaultApps.kinds

            ChoiceRow {
                id: row

                required property var modelData
                // all apps listed, after "Other…"
                property bool everything: false
                readonly property string current: DefaultApps.currentId(modelData.id)

                title: modelData.name
                popupLayer: page.popupLayer
                value: current
                options: {
                    const list = DefaultApps.choices(row.modelData.id, row.everything)
                        .map(e => ({ text: e.name, value: DefaultApps.bare(e.id), icon: e.icon, appIcon: true }));
                    if (row.current === "") list.unshift({ text: "None", value: "" });
                    if (!row.everything) list.push({ text: "Other…", value: page.other });
                    return list;
                }
                onActivated: v => {
                    if (v === page.other) {
                        row.everything = true;
                        Qt.callLater(() => row.box.openList());
                        return;
                    }
                    row.everything = false;
                    if (v !== "" && v !== row.current) DefaultApps.choose(row.modelData.id, v);
                }
            }
        }
    }

    Note {
        Layout.leftMargin: 4
        visible: DefaultApps.error !== ""
        text: DefaultApps.error
        color: Theme.negative
    }

    Note {
        Layout.leftMargin: 4
        text: "Meta+E opens the file manager and Ctrl+Alt+T the terminal. Apps that run in a terminal open in this one too."
    }
}
