import QtQuick
import QtQuick.Layouts
import qs.common
import qs.services

// Light or dark mode, the accent color, fonts, icons and the
// mouse pointer. Saved where KDE keeps them, so apps use them too
// (services/Appearance.qml). And the login screen (services/LoginScreen.qml).
SettingsPage {
    id: page

    title: "Appearance"
    description: "Colors, fonts, icons and the mouse pointer, for Kirkshell and your apps."

    onShown: {
        Appearance.load();
        IconTheme.problem = "";
        LoginScreen.load();
        LoginScreen.error = "";
        failure.text = "";
    }

    // Accent colors to pick from: the default first
    readonly property var accents: [String(Theme.purple), "#3d8fe9", "#12a594", "#46a758", "#f2a93b",
                                    "#e9643a", "#e5484d", "#e93a9a", "#8b8d98"]
    // The one in use
    readonly property string accent: String(Theme.accent)

    function withCurrent(list, current) {
        const l = list.slice();
        if (current !== "" && !l.includes(current)) l.push(current);
        return l;
    }

    function sizes(list, current) {
        const l = list.slice();
        if (!l.includes(current)) l.push(current);
        return l.sort((a, b) => a - b).map(s => ({ value: s, text: String(s) }));
    }

    readonly property var fontFamilies: withCurrent(Qt.fontFamilies(), Appearance.fontFamily(Appearance.font))
                                        .sort((a, b) => a.localeCompare(b)).map(f => ({ value: f, text: f }))
    readonly property var monoFamilies: withCurrent(Appearance.monoFonts.length > 0 ? Appearance.monoFonts : Qt.fontFamilies(),
                                                    Appearance.fontFamily(Appearance.fixedFont))
                                        .sort((a, b) => a.localeCompare(b)).map(f => ({ value: f, text: f }))
    readonly property var fontSizes: [8, 9, 10, 11, 12, 13, 14, 16, 18, 20]

    // ---- Light or dark (Kirkus Light or Kirkus Dark)
    readonly property var modes: [
        { dark: false, name: "Light", scheme: Appearance.lightScheme },
        { dark: true, name: "Dark", scheme: Appearance.darkScheme }
    ].filter(m => m.scheme)

    Card {
        SettingRow {
            title: "Light or dark"
            note: Appearance.loaded && page.modes.length === 0 ? "No light or dark colors were found. Run the install line again to put them back."
                : AppLook.qt6ct ? "KDE apps that are open take new colors once they're opened again." : ""
            below: true

            Flow {
                Layout.fillWidth: true
                spacing: 14

                Repeater {
                    model: page.modes

                    Item {
                        id: card

                        required property var modelData
                        readonly property var p: modelData.scheme.preview
                        readonly property bool current: modelData.dark === Theme.dark

                        width: 146
                        height: 112

                        Rectangle {
                            id: frame
                            width: parent.width
                            height: 86
                            radius: Theme.cardRadius
                            color: card.p.window
                            border.width: card.current ? 2 : 1
                            border.color: card.current ? Theme.accent
                                          : cardMouse.containsMouse ? Theme.alpha(Theme.accent, 0.6) : Theme.line
                            clip: true

                            // a little window: its title bar, a list with a selected row
                            Rectangle {
                                x: 1
                                y: 1
                                width: parent.width - 2
                                height: 16
                                radius: Theme.cardRadius - 1
                                color: card.p.header

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 40
                                    height: 3
                                    radius: 1.5
                                    color: card.p.text
                                    opacity: 0.7
                                }
                            }

                            Rectangle {
                                x: 10
                                y: 26
                                width: parent.width - 20
                                height: 50
                                radius: 6
                                color: card.p.view

                                Column {
                                    x: 6
                                    y: 6
                                    spacing: 5
                                    Repeater {
                                        model: 3
                                        Rectangle {
                                            required property int index
                                            width: card.width - 32
                                            height: 9
                                            radius: 4
                                            color: index !== 1 ? "transparent"
                                                 : Theme.parseColor(Appearance.modeAccent(card.modelData.scheme.id), card.p.selection)

                                            Rectangle {
                                                x: 4
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: [56, 70, 44][parent.index]
                                                height: 3
                                                radius: 1.5
                                                color: card.p.text
                                                opacity: 0.75
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        KText {
                            anchors.top: frame.bottom
                            anchors.topMargin: 6
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: card.modelData.name
                            font.weight: card.current ? Font.DemiBold : Font.Normal
                        }

                        MouseArea {
                            id: cardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            // (the marked one too, if the colors are from elsewhere)
                            onClicked: if (Appearance.pickedScheme !== card.modelData.scheme.id) Appearance.setMode(card.modelData.dark)
                        }
                    }
                }
            }
        }

        SettingRow {
            title: "Accent color"
            note: "For selected items, focus, switches" + (IconTheme.used ? ", folders" : "")
                  + (LoginScreen.used ? " and the lock and login screens." : " and the lock screen.")
                  + " Some apps change only when they open again."
            below: true

            Flow {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: page.accents

                    Swatch {
                        required property string modelData
                        required property int index
                        swatch: modelData
                        selected: page.accent === modelData
                        tooltip: index === 0 ? "The default" : ""
                        onPicked: Appearance.setAccent(modelData)
                    }
                }

                // the color scheme's own, if it isn't one of these
                Swatch {
                    visible: Appearance.schemeAccent !== "" && !page.accents.includes(Appearance.schemeAccent.toLowerCase())
                    swatch: Appearance.schemeAccent || Theme.accent
                    selected: Appearance.accent === "" && page.accent === swatch.toLowerCase()
                    tooltip: "The color scheme's own"
                    own: true
                    onPicked: Appearance.setAccent("")
                }

                // one of your own: #rrggbb
                KTextField {
                    id: customAccent
                    width: 110
                    height: 32
                    placeholder: "#rrggbb"
                    text: Appearance.accent !== "" && !page.accents.includes(page.accent) ? page.accent : ""
                    onKeyPressed: invalid = false
                    onAccepted: {
                        // #rrggbb or #rgb, with or without the #
                        let t = text.trim().replace(/^#/, "");
                        if (/^[0-9a-fA-F]{3}$/.test(t)) t = t.split("").map(ch => ch + ch).join("");
                        invalid = !/^[0-9a-fA-F]{6}$/.test(t);
                        if (!invalid) Appearance.setAccent("#" + t);
                    }
                }
            }
        }
    }

    Section {
        title: "Effects"

        Card {
            SwitchRow {
                title: "Reduce transparency"
                note: "The panel and pop-ups turn solid, with no blur behind them. Worth a try if they open slowly."
                checked: Settings.reduceTransparency
                onToggled: c => {
                    Settings.reduceTransparency = c;
                    Session.reloadHyprland();
                }
            }
        }
    }

    // ---- Fonts
    Section {
        title: "Fonts"
        note: "Menus, toolbars and window titles use the text font too. Some apps change only when they open again."

        Card {
            SettingRow {
                title: "Text"

                KComboBox {
                    popupLayer: page.popupLayer
                    value: Appearance.fontFamily(Appearance.font)
                    options: page.fontFamilies
                    onActivated: v => Appearance.setFont(v, Appearance.fontSize(Appearance.font))
                }
                KComboBox {
                    Layout.preferredWidth: 72
                    popupLayer: page.popupLayer
                    value: Appearance.fontSize(Appearance.font)
                    options: page.sizes(page.fontSizes, Appearance.fontSize(Appearance.font))
                    onActivated: v => Appearance.setFont(Appearance.fontFamily(Appearance.font), v)
                }
            }

            SettingRow {
                title: "Fixed width"
                note: "For the terminal and code."

                KComboBox {
                    popupLayer: page.popupLayer
                    value: Appearance.fontFamily(Appearance.fixedFont)
                    options: page.monoFamilies
                    onActivated: v => Appearance.setFixedFont(v, Appearance.fontSize(Appearance.fixedFont))
                }
                KComboBox {
                    Layout.preferredWidth: 72
                    popupLayer: page.popupLayer
                    value: Appearance.fontSize(Appearance.fixedFont)
                    options: page.sizes(page.fontSizes, Appearance.fontSize(Appearance.fixedFont))
                    onActivated: v => Appearance.setFixedFont(Appearance.fontFamily(Appearance.fixedFont), v)
                }
            }
        }
    }

    // ---- Icons and pointer
    Section {
        title: "Icons and pointer"

        Card {
            ChoiceRow {
                title: "Icons"
                note: IconTheme.getting ? "Getting the Conflux icons…"
                    : IconTheme.problem !== "" ? IconTheme.problem
                    : (IconTheme.used ? "Conflux, by MoshiurRahmanAdib, for apps, files and folders. " : "For apps, files and folders. ")
                      + "Kirkshell's buttons and menus have Lucide's line icons."
                noteColor: IconTheme.problem !== "" ? Theme.negative : Theme.textMuted
                popupLayer: page.popupLayer
                value: Appearance.iconTheme
                options: {
                    const list = Appearance.iconThemes.map(t => ({ value: t.id, text: t.name }));
                    if (!list.some(o => o.value === Appearance.iconTheme))
                        list.push({ value: Appearance.iconTheme, text: Appearance.iconTheme });
                    return list;
                }
                onActivated: v => {
                    IconTheme.problem = "";
                    Appearance.setIconTheme(v);
                }
            }

            SettingRow {
                title: "Mouse pointer"

                KComboBox {
                    popupLayer: page.popupLayer
                    value: Appearance.cursorTheme
                    options: {
                        const list = Appearance.cursorThemes.map(t => ({ value: t.id, text: t.name }));
                        if (!list.some(o => o.value === Appearance.cursorTheme))
                            list.push({ value: Appearance.cursorTheme, text: Appearance.cursorTheme });
                        return list;
                    }
                    onActivated: v => Appearance.setCursor(v, Appearance.cursorSize)
                }
                KComboBox {
                    Layout.preferredWidth: 72
                    popupLayer: page.popupLayer
                    value: Appearance.cursorSize
                    options: page.sizes([24, 30, 36, 48, 60, 72], Appearance.cursorSize)
                    onActivated: v => Appearance.setCursor(Appearance.cursorTheme, v)
                }
            }
        }
    }

    // ---- Login screen (Kirkshell's is for SDDM)
    Section {
        visible: LoginScreen.sddm
        title: "Login screen"

        Card {
            SwitchRow {
                enabled: LoginScreen.installed && !LoginScreen.busy
                title: "Match the lock screen"
                note: LoginScreen.error !== "" ? LoginScreen.error
                    : !LoginScreen.installed ? "To get this, run kirkshell update in Konsole."
                    : "Your wallpaper, accent color and clock before you log in, too. For everyone who uses this computer."
                noteColor: LoginScreen.error !== "" ? Theme.negative : Theme.textMuted
                checked: LoginScreen.used
                onToggled: c => LoginScreen.set(c)
            }

            SettingRow {
                visible: LoginScreen.installed
                title: "See how it looks"
                note: "It fills the screen until you press Esc."

                KButton {
                    text: "Preview"
                    onClicked: LoginScreen.preview()
                }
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
        target: Appearance
        function onFailed(message) {
            failure.text = message;
        }
    }

    // A round color to pick
    component Swatch: Item {
        id: sw

        property string swatch: ""
        property bool selected: false
        property bool own: false
        property string tooltip: ""
        signal picked()

        width: 32
        height: 32

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: sw.selected ? Theme.text : swMouse.containsMouse ? Theme.alpha(Theme.text, 0.4) : "transparent"
        }

        Rectangle {
            anchors.centerIn: parent
            width: 24
            height: 24
            radius: 12
            color: sw.swatch

            // the color scheme's own: a ring of it
            Rectangle {
                visible: sw.own
                anchors.centerIn: parent
                width: 12
                height: 12
                radius: 6
                color: Theme.card
            }
        }

        MouseArea {
            id: swMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: sw.picked()
        }

        Tooltip {
            target: sw
            show: swMouse.containsMouse && sw.tooltip !== ""
            text: sw.tooltip
        }
    }
}
