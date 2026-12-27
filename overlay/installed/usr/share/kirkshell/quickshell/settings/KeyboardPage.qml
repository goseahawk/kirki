import QtQuick
import QtQuick.Layouts
import qs.common
import qs.services

// Keyboard layouts, typing (key repeat, NumLock) and whether a USB keyboard
// wakes the computer.
//
// Layouts and typing are saved where Plasma keeps them (kxkbrc and
// kcminputrc), and Hyprland uses them at once (services/Keyboard.qml). The
// keyboard wake part (share/kirkshell-keyboard-wake) runs as the computer
// goes to sleep and reads its setting from settings.json then.
SettingsPage {
    id: page

    title: "Keyboard"
    description: "Layouts for the languages you type in, how keys repeat, and waking the computer."

    onShown: {
        failure.text = "";
        Keyboard.load();
    }
    onVisibleChanged: if (!visible) adding = false

    // Choosing a layout to add
    property bool adding: false
    property string search: ""
    readonly property var matches: {
        const words = search.toLowerCase().split(/\s+/).filter(w => w !== "");
        return Keyboard.all.filter(l => {
            if (Keyboard.has(l)) return false;
            const text = (l.name + " " + l.layout + " " + l.variant).toLowerCase();
            return words.every(w => text.includes(w));
        });
    }

    // Keys that switch layouts (XKB options), besides Meta+Alt+K
    readonly property var switchKeys: {
        const list = [
            { value: "", text: "Meta+Alt+K" },
            { value: "grp:alt_shift_toggle", text: "Alt+Shift" },
            { value: "grp:ctrl_shift_toggle", text: "Ctrl+Shift" },
            { value: "grp:win_space_toggle", text: "Meta+Space" },
            { value: "grp:ctrl_space_toggle", text: "Ctrl+Space" },
            { value: "grp:caps_toggle", text: "Caps Lock" },
            { value: "grp:shifts_toggle", text: "Both Shift keys" },
        ];
        const now = Keyboard.switchKey;
        if (now !== "" && !list.some(o => o.value === now)) list.push({ value: now, text: now });
        return list;
    }

    // ---- Layouts
    Section {
        title: "Layouts"
        note: Keyboard.layouts.length > 1
              ? "The first one is used when you log in. Switch between them with the keys below, or click the layout on the panel."
              : "Add a layout to type in another language too."

        ListBox {
            id: layoutList

            Repeater {
                model: Keyboard.layouts

                Item {
                    id: row

                    required property var modelData
                    required property int index

                    width: layoutList.rowWidth
                    height: 44

                    RowLine { first: row.index === 0 }

                    Rectangle {
                        id: badge
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(34, code.implicitWidth + 14)
                        height: 22
                        radius: 4
                        color: Theme.alpha(Theme.text, 0.1)

                        KText {
                            id: code
                            anchors.centerIn: parent
                            text: Keyboard.labelOf(row.modelData)
                            font.pointSize: Theme.smallFontSize
                            font.weight: Font.DemiBold
                        }
                    }

                    KText {
                        anchors.left: badge.right
                        anchors.leftMargin: 10
                        anchors.right: buttons.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: Keyboard.nameOf(row.modelData)
                    }

                    Row {
                        id: buttons
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        visible: Keyboard.layouts.length > 1

                        IconButton {
                            icon: "arrow-up"
                            iconSize: 16
                            tooltip: "Move up"
                            enabled: row.index > 0
                            opacity: enabled ? 1 : 0.35
                            onClicked: Keyboard.moveLayout(row.index, -1)
                        }
                        IconButton {
                            icon: "arrow-down"
                            iconSize: 16
                            tooltip: "Move down"
                            enabled: row.index < Keyboard.layouts.length - 1
                            opacity: enabled ? 1 : 0.35
                            onClicked: Keyboard.moveLayout(row.index, 1)
                        }
                        IconButton {
                            icon: "x"
                            iconSize: 16
                            tooltip: "Remove"
                            onClicked: Keyboard.removeLayout(row.index)
                        }
                    }
                }
            }
        }

        KButton {
            text: page.adding ? "Done" : "Add Layout…"
            icon: page.adding ? "check" : "plus"
            onClicked: {
                page.adding = !page.adding;
                searchField.text = "";
                if (page.adding) searchField.forceFocus();
            }
        }

        KTextField {
            id: searchField
            visible: page.adding
            Layout.fillWidth: true
            Layout.maximumWidth: 600
            icon: "search"
            placeholder: "Search for a language or country"
            onTextChanged: page.search = text
            onAccepted: {
                if (page.search.trim() === "" || page.matches.length === 0) return;
                Keyboard.addLayout(page.matches[0]);
                text = "";
            }
        }

        ListBox {
            id: choices
            visible: page.adding

            ListView {
                id: choiceView
                width: choices.rowWidth
                height: 240
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: page.matches

                delegate: Item {
                    id: choice

                    required property var modelData
                    required property int index

                    width: choiceView.width
                    height: 34

                    HoverRect {
                        anchors.fill: parent
                        anchors.margins: 1
                        hovered: choiceMouse.containsMouse
                        pressed: choiceMouse.pressed
                    }

                    KText {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.right: choiceCode.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: choice.modelData.name
                    }

                    KText {
                        id: choiceCode
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: Keyboard.key(choice.modelData)
                        color: Theme.textMuted
                        font.pointSize: Theme.smallFontSize
                    }

                    MouseArea {
                        id: choiceMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: Keyboard.addLayout(choice.modelData)
                    }
                }
            }

            KText {
                visible: page.matches.length === 0
                width: choices.rowWidth
                height: 34
                leftPadding: 12
                verticalAlignment: Text.AlignVCenter
                text: Keyboard.all.length === 0 ? "The list of layouts could not be read." : "No layouts found."
                color: Theme.textMuted
            }
        }

        Card {
            visible: Keyboard.layouts.length > 1

            ChoiceRow {
                title: "Switch layouts with"
                note: Keyboard.switchKey !== "" ? "Meta+Alt+K works too." : ""
                popupLayer: page.popupLayer
                value: Keyboard.switchKey
                options: page.switchKeys
                onActivated: v => Keyboard.setSwitchKey(v)
            }
        }
    }

    // ---- Typing
    Section {
        title: "Typing"

        Card {
            SwitchRow {
                title: "Repeat a key while it is held down"
                checked: Keyboard.repeat
                onToggled: c => Keyboard.setRepeat(c)
            }

            SliderRow {
                visible: Keyboard.repeat
                title: "Wait before repeating"
                from: 150
                to: 1000
                step: 10
                value: Keyboard.repeatDelay
                valueText: Keyboard.repeatDelay + " ms"
                onMoved: v => Keyboard.setRepeatDelay(Math.round(v))
            }

            SliderRow {
                visible: Keyboard.repeat
                title: "Repeat speed"
                from: 5
                to: 60
                step: 1
                value: Keyboard.repeatRate
                valueText: Keyboard.repeatRate + "/s"
                onMoved: v => Keyboard.setRepeatRate(Math.round(v))
            }

            SettingRow {
                title: "Try it"

                KTextField {
                    implicitWidth: 280
                    placeholder: "Type here, or hold a key down"
                }
            }

            SwitchRow {
                title: "Turn NumLock on when you log in"
                checked: Keyboard.numLock
                onToggled: c => Keyboard.setNumLock(c)
            }
        }
    }

    // ---- Waking up
    Section {
        title: "Waking up"

        Card {
            SwitchRow {
                title: "Wake the computer with a USB keyboard"
                note: "Press any key, even with the lid closed. If the computer wakes up again right after going to sleep, turn this off."
                checked: Settings.keyboardWake
                onToggled: c => Settings.keyboardWake = c
            }
        }
    }

    Note {
        id: failure
        Layout.leftMargin: 4
        visible: text !== ""
        color: Theme.negative
        font.pointSize: Theme.fontSize
    }

    Connections {
        target: Keyboard
        function onFailed(message) {
            failure.text = message;
        }
    }
}
