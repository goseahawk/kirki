import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower
import qs.common
import qs.services

// What the computer does when you leave it alone, the power button, the
// power profile and the low battery warning. The times are read by
// "kirkshell idle daemon" (hypridle), which starts again when they change.
SettingsPage {
    id: page

    title: "Power"
    description: "What happens when you leave the computer alone, and when you press the power button."

    onShown: Power.checkIdleConfig()

    // Times to choose from, in seconds (0: never), with the current one if
    // it was set to another in settings.json
    function times(minutes, current) {
        const list = minutes.map(m => m * 60);
        if (list.indexOf(current) < 0) list.push(current);
        list.sort((a, b) => (a === 0) - (b === 0) || a - b);
        return list.map(s => ({ value: s, text: timeText(s) }));
    }

    function timeText(s) {
        if (s <= 0) return "Never";
        if (s % 3600 === 0) return s / 3600 + (s === 3600 ? " hour" : " hours");
        if (s % 60 === 0) return s / 60 + (s === 60 ? " minute" : " minutes");
        return s + " seconds";
    }

    readonly property var screenTimes: [1, 2, 3, 5, 10, 15, 20, 30, 60, 0]
    readonly property var sleepTimes: [5, 10, 15, 20, 30, 60, 120, 180, 0]

    Note {
        Layout.leftMargin: 4
        visible: Power.ownIdleConfig
        color: Theme.negative
        font.pointSize: Theme.fontSize
        text: "Your own settings in ~/.config/kirkshell/hypridle.conf are used instead of the times below. To use these, remove that file, then log out and in."
    }

    Section {
        title: "When you leave the computer alone"
        note: "Video and calls keep the screen on." + (Power.hasBattery
              ? " To keep the computer awake for a while, click the battery in Quick Settings and turn on “Block sleep and screen locking”." : "")

        Card {
            enabled: !Power.ownIdleConfig

            ChoiceRow {
                title: "Lock the screen after"
                popupLayer: page.popupLayer
                value: Settings.lockAfter
                options: page.times(page.screenTimes, Settings.lockAfter)
                onActivated: v => Settings.lockAfter = v
            }

            ChoiceRow {
                title: "Turn off the screen after"
                popupLayer: page.popupLayer
                value: Settings.screenOffAfter
                options: page.times(page.screenTimes, Settings.screenOffAfter)
                onActivated: v => Settings.screenOffAfter = v
            }

            SwitchRow {
                title: "Dim the screen first"
                note: "Half a minute before it locks or turns off."
                checked: Settings.dimScreen
                onToggled: c => Settings.dimScreen = c
            }

            ChoiceRow {
                visible: Power.hasBattery
                title: "Sleep on battery after"
                popupLayer: page.popupLayer
                value: Settings.sleepOnBattery
                options: page.times(page.sleepTimes, Settings.sleepOnBattery)
                onActivated: v => Settings.sleepOnBattery = v
            }

            ChoiceRow {
                title: Power.hasBattery ? "Sleep when plugged in after" : "Sleep after"
                popupLayer: page.popupLayer
                value: Settings.sleepPluggedIn
                options: page.times(page.sleepTimes, Settings.sleepPluggedIn)
                onActivated: v => Settings.sleepPluggedIn = v
            }
        }
    }

    Section {
        title: Power.hasBattery ? "Power button and battery" : "Power button"

        Card {
            ChoiceRow {
                title: "When you press the power button"
                popupLayer: page.popupLayer
                value: Settings.powerButton
                options: [
                    { value: "logout", text: "Show the log out screen" },
                    { value: "sleep", text: "Put the computer to sleep" },
                    { value: "lock", text: "Lock the screen" },
                    { value: "shutdown", text: "Shut the computer down" },
                    { value: "nothing", text: "Do nothing" }
                ]
                onActivated: v => Settings.powerButton = v
            }

            ChoiceRow {
                visible: Power.hasProfiles
                title: "Power profile"
                popupLayer: page.popupLayer
                value: Power.profile
                options: {
                    const list = [
                        { value: PowerProfile.PowerSaver, text: "Power Save", icon: "leaf" },
                        { value: PowerProfile.Balanced, text: "Balanced", icon: "scale" }
                    ];
                    if (Power.hasPerformance)
                        list.push({ value: PowerProfile.Performance, text: "Performance", icon: "gauge" });
                    return list;
                }
                onActivated: v => Power.setProfile(v)
            }

            ChoiceRow {
                visible: Power.hasBattery
                title: "Warn when the battery is low"
                popupLayer: page.popupLayer
                value: Settings.lowBattery
                options: {
                    const list = [5, 10, 15, 20, 25];
                    if (Settings.lowBattery > 0 && list.indexOf(Settings.lowBattery) < 0) list.push(Settings.lowBattery);
                    list.sort((a, b) => a - b);
                    return list.map(p => ({ value: p, text: "At " + p + "%" })).concat([{ value: 0, text: "Never" }]);
                }
                onActivated: v => Settings.lowBattery = v
            }
        }
    }
}
