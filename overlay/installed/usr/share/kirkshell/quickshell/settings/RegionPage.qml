import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.services

// The language apps use, and how dates, times, numbers and money are
// written (services/Languages.qml). They apply from the next login.
SettingsPage {
    id: page

    title: "Region & Language"
    description: "The language apps show their words in, and how dates, times, numbers and money are written."

    onShown: Languages.load()

    SystemClock {
        id: clock
        enabled: page.visible
        precision: SystemClock.Minutes
    }

    Card {
        ChoiceRow {
            title: "Language"
            note: "Apps show their words in it where they have them, else in English."
            popupLayer: page.popupLayer
            enabled: Languages.loaded && !Languages.busy
            value: Languages.currentLanguage
            options: {
                // (one entry for each language and country; the value
                // is what LANGUAGE takes, de_DE)
                const seen = {};
                const list = [];
                for (const l of Languages.locales) {
                    if (seen[l.qt] || l.name.indexOf("@") > 0) continue;
                    seen[l.qt] = true;
                    list.push({ text: l.text, value: l.qt, keywords: l.keywords });
                }
                const now = Languages.currentLanguage;
                if (now !== "" && !seen[now]) list.unshift({ text: Languages.textOf(now), value: now });
                return list;
            }
            onActivated: v => {
                if (v !== Languages.currentLanguage) Languages.setLanguage(v);
            }
        }

        ChoiceRow {
            title: "Formats"
            note: Languages.busy ? "Adding it to the computer…"
                : Languages.currentFormats !== "" ? Languages.sample(Languages.currentFormats, clock.date) : ""
            popupLayer: page.popupLayer
            enabled: Languages.loaded && !Languages.busy
            value: {
                const l = Languages.find(Languages.currentFormats);
                return l ? l.name : Languages.currentFormats;
            }
            options: {
                const list = Languages.locales.map(l => ({ text: l.text, value: l.name, keywords: l.keywords }));
                const now = Languages.currentFormats;
                if (now !== "" && !Languages.find(now)) list.unshift({ text: Languages.textOf(now), value: now });
                return list;
            }
            onActivated: v => {
                if (Languages.norm(v) !== Languages.norm(Languages.currentFormats)) Languages.setFormats(v);
            }
        }

        SettingRow {
            visible: Languages.changed
            note: "Apps use these from the next time you log in."

            KButton {
                text: "Log Out…"
                onClicked: Session.showLogout("logout")
            }
        }
    }

    Note {
        Layout.leftMargin: 4
        visible: Languages.error !== ""
        text: Languages.error
        color: Theme.negative
    }

    Note {
        Layout.leftMargin: 4
        text: "A format the computer doesn't have yet is added to it first, which asks for an administrator's password. The time can also be 12- or 24-hour whatever the format: see Date & Time."
    }
}
