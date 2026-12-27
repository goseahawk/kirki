import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.services

// Do Not Disturb, how long notification pop-ups stay and where, and which
// apps' notifications pop up. Notifications always go in the list the clock
// on the panel opens.
SettingsPage {
    id: page

    title: "Notifications"
    description: "They pop up for a few seconds, then wait in the list the clock on the panel opens."

    // The apps that have sent notifications, by name
    readonly property var apps: {
        const all = Settings.notificationApps || {};
        return Object.keys(all).map(k => ({ key: k, name: all[k].name || k, icon: all[k].icon || "" }))
            .sort((a, b) => a.name.localeCompare(b.name));
    }

    Card {
        SwitchRow {
            title: "Do Not Disturb"
            note: "Only urgent notifications pop up, such as a low battery. The rest go straight to the list."
            checked: Settings.doNotDisturb
            onToggled: c => Notifs.setDnd(c)
        }

        ChoiceRow {
            title: "Pop-ups stay for"
            note: "Long ones stay up to twice as long, and pointing at one keeps it open."
            popupLayer: page.popupLayer
            value: Settings.notificationSeconds
            options: {
                const list = [3, 5, 8, 10, 15, 30];
                if (list.indexOf(Settings.notificationSeconds) < 0) list.push(Settings.notificationSeconds);
                list.sort((a, b) => a - b);
                return list.map(s => ({ value: s, text: s + (s === 1 ? " second" : " seconds") }));
            }
            onActivated: v => Settings.notificationSeconds = v
        }

        ChoiceRow {
            title: "Pop-ups go in"
            popupLayer: page.popupLayer
            value: Settings.notificationPosition
            options: [
                { value: "bottom-right", text: "The bottom-right corner" },
                { value: "top-right", text: "The top-right corner" },
                { value: "top-left", text: "The top-left corner" },
                { value: "bottom-left", text: "The bottom-left corner" }
            ]
            onActivated: v => Settings.notificationPosition = v
        }
    }

    Section {
        title: "Apps"
        note: page.apps.length > 0
              ? "Turn off an app's pop-ups and its notifications only go in the list."
              : "Apps show up here once they have sent a notification."

        ListBox {
            id: appList
            visible: page.apps.length > 0

            Repeater {
                model: page.apps

                Item {
                    id: app

                    required property var modelData
                    required property int index
                    readonly property bool on: Notifs.popupsOn(modelData.key)

                    width: appList.rowWidth
                    height: 40

                    RowLine { first: app.index === 0 }

                    EntryIcon {
                        id: appIcon
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        name: app.modelData.icon
                        appIcon: true
                        instead: "bell"
                        size: 22
                    }

                    KText {
                        anchors.left: appIcon.right
                        anchors.leftMargin: 10
                        anchors.right: appSwitch.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: app.modelData.name
                        color: app.on ? Theme.text : Theme.textMuted
                    }

                    KSwitch {
                        id: appSwitch
                        anchors.right: forget.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        checked: app.on
                        onToggled: c => Notifs.setPopups(app.modelData.key, c)
                    }

                    IconButton {
                        id: forget
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "x"
                        iconSize: 16
                        tooltip: "Take off the list (it comes back with its next notification)"
                        onClicked: Notifs.forgetApp(app.modelData.key)
                    }
                }
            }
        }
    }
}
