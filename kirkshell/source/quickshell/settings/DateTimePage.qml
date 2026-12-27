import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.services

// The time zone, setting the clock (from the internet or by hand) and how
// the clock shows the time. The time zone and the clock are the computer's
// (services/DateTime.qml); the clock's format is Kirkshell's.
SettingsPage {
    id: page

    title: "Date & Time"
    description: "The time zone, setting the clock, and how the time is shown."

    onShown: {
        DateTime.load();
        fill();
    }

    // the date and time boxes start at now
    function fill() {
        const now = new Date();
        dateField.text = Qt.formatDate(now, "yyyy-MM-dd");
        timeField.text = Qt.formatTime(now, "HH:mm");
    }

    readonly property bool byHand: DateTime.loaded && !DateTime.automatic
    onByHandChanged: if (byHand) fill()

    SystemClock {
        id: clock
        enabled: page.visible
        precision: SystemClock.Seconds
    }

    // The time now
    ColumnLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        spacing: 0

        KText {
            text: Qt.formatTime(clock.date, Settings.timeFormat(true))
            font.pointSize: Theme.fontSize + 14
            font.weight: Font.Light
        }
        KText {
            text: Qt.locale().toString(clock.date, Qt.locale().dateFormat(Locale.LongFormat)) +
                  (DateTime.timeZone !== "" ? "  ·  " + DateTime.zoneName(DateTime.timeZone) : "")
            color: Theme.textMuted
        }
    }

    Note {
        Layout.leftMargin: 4
        visible: !DateTime.available
        color: Theme.negative
        font.pointSize: Theme.fontSize
        text: "The computer's clock settings could not be read (timedatectl did not answer)."
    }

    Card {
        ChoiceRow {
            title: "Time zone"
            popupLayer: page.popupLayer
            enabled: DateTime.loaded && !DateTime.busy && DateTime.zones.length > 0
            value: DateTime.timeZone
            options: {
                const list = DateTime.zones.map(z => ({ text: DateTime.zoneName(z), value: z, keywords: z }));
                if (DateTime.timeZone !== "" && DateTime.zones.indexOf(DateTime.timeZone) < 0)
                    list.unshift({ text: DateTime.zoneName(DateTime.timeZone), value: DateTime.timeZone });
                return list;
            }
            onActivated: v => DateTime.setTimeZone(v)
        }

        SwitchRow {
            title: "Set the time automatically"
            enabled: DateTime.loaded && DateTime.canAutomatic && !DateTime.busy
            checked: DateTime.automatic
            note: !DateTime.canAutomatic ? "Nothing on this computer can set the clock from the internet."
                : DateTime.automatic ? (DateTime.synced ? "From the internet. The clock is right." : "From the internet, once the computer is online.")
                : "From the internet."
            onToggled: c => DateTime.setAutomatic(c)
        }

        SettingRow {
            visible: page.byHand
            title: "Date and time"

            KTextField {
                id: dateField
                implicitWidth: 120
                placeholder: "2026-12-31"
                onAccepted: setButton.clicked()
            }
            KTextField {
                id: timeField
                implicitWidth: 76
                placeholder: "13:45"
                onAccepted: setButton.clicked()
            }
            KButton {
                id: setButton
                text: "Set"
                enabled: !DateTime.busy
                onClicked: DateTime.setTime(dateField.text.trim(), timeField.text.trim())
            }
        }
    }

    Note {
        Layout.leftMargin: 4
        visible: DateTime.error !== ""
        text: DateTime.error
        color: Theme.negative
    }

    Note {
        Layout.leftMargin: 4
        Layout.topMargin: -6
        text: "The time zone and the time are the computer's, for everyone who uses it: changing them asks for an administrator's password."
    }

    Section {
        title: "The clock"

        Card {
            ChoiceRow {
                title: "Show the time as"
                note: "On the panel and the lock screen. Whether the panel shows the date and seconds is in Desktop."
                popupLayer: page.popupLayer
                options: [
                    { text: "Your language has it", value: "" },
                    { text: "24-hour (13:45)", value: "24h" },
                    { text: "12-hour (1:45 PM)", value: "12h" }
                ]
                value: Settings.clockFormat
                onActivated: v => Settings.clockFormat = v
            }
        }
    }
}
