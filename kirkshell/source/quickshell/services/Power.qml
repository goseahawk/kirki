pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.common
import "words.js" as Words

// Battery and power profile (UPower and power-profiles-daemon), the warning
// when the battery runs low, the power button, and what happens when you
// leave the computer alone (Kirkshell Settings > Power)
Singleton {
    id: root

    readonly property var battery: {
        const d = UPower.displayDevice;
        if (d && d.ready && d.isPresent && d.isLaptopBattery) return d;
        return UPower.devices.values.find(x => x.isLaptopBattery && x.isPresent) || null;
    }
    readonly property bool hasBattery: battery !== null
    readonly property real percent: hasBattery ? Math.round(battery.percentage * 100) : 0
    readonly property bool charging: hasBattery && (battery.state === UPowerDeviceState.Charging || battery.state === UPowerDeviceState.PendingCharge)
    readonly property bool full: hasBattery && battery.state === UPowerDeviceState.FullyCharged
    readonly property bool pluggedIn: !UPower.onBattery

    readonly property string icon: {
        if (!hasBattery) return "battery-level-0";
        return charging || (full && pluggedIn) ? "battery-charging" : "battery-level-" + percent;
    }

    readonly property string status: {
        if (!hasBattery) return "";
        if (full) return "Fully charged";
        if (charging) {
            const t = battery.timeToFull;
            return "Charging" + (t > 0 ? ", " + Words.duration(t) + " until full" : "");
        }
        if (pluggedIn) return "Plugged in, not charging";
        const t = battery.timeToEmpty;
        return t > 0 ? Words.duration(t) + " remaining" : "Discharging";
    }

    // Power profiles, when power-profiles-daemon is running
    property bool hasProfiles: false
    readonly property int profile: PowerProfiles.profile
    readonly property bool hasPerformance: PowerProfiles.hasPerformanceProfile

    function setProfile(p) {
        PowerProfiles.profile = p;
    }

    Process {
        running: true
        command: ["sh", "-c", "busctl --system list --no-pager --no-legend 2>/dev/null | grep -qE '^(net.hadess.PowerProfiles|org.freedesktop.UPower.PowerProfiles) '"]
        onExited: code => root.hasProfiles = code === 0
    }

    // ---- Leaving the computer alone
    // hypridle does it ("kirkshell idle daemon"), with the settings in
    // settings.json as they were when it started, so it starts again when
    // they change. Your own ~/.config/kirkshell/hypridle.conf comes first.
    property bool ownIdleConfig: false
    readonly property string idleSettings: [Settings.dimScreen, Settings.lockAfter, Settings.screenOffAfter,
                                            Settings.sleepOnBattery, Settings.sleepPluggedIn].join(" ")
    property string appliedIdleSettings: ""

    onIdleSettingsChanged: idleRestart.restart()
    Component.onCompleted: {
        appliedIdleSettings = idleSettings;
        checkIdleConfig();
        warnIfLow();
    }

    function checkIdleConfig() {
        ownIdleCheck.running = true;
    }

    Process {
        id: ownIdleCheck
        command: ["test", "-f", Settings.dir + "/hypridle.conf"]
        onExited: code => root.ownIdleConfig = code === 0
    }

    Timer {
        id: idleRestart
        interval: 1500
        onTriggered: {
            if (root.idleSettings === root.appliedIdleSettings) return;
            root.appliedIdleSettings = root.idleSettings;
            Quickshell.execDetached(["systemctl", "--user", "try-restart", "kirkshell-idle.service"]);
        }
    }

    // ---- The power button: what Kirkshell Settings says. On the lock
    // screen only "sleep" does anything.
    function powerButton() {
        const action = Settings.powerButton;
        if (action === "sleep") Session.suspend();
        else if (Session.locked || action === "nothing") return;
        else if (action === "lock") Session.lock();
        else if (action === "shutdown") {
            Session.showLogout("shutdown");
            Session.leave("shutdown");
        } else Session.showLogout("logout");
    }

    // ---- A warning when the battery runs low, gone again when you plug in
    readonly property bool low: hasBattery && !pluggedIn && Settings.lowBattery > 0 && percent > 0 && percent <= Settings.lowBattery
    property bool warned: false
    property string warning: ""

    onLowChanged: warnIfLow()

    function warnIfLow() {
        if (low && !warned) {
            warned = true;
            lowWarning.running = false;
            lowWarning.command = ["notify-send", "--print-id", "--app-name=Power", "--urgency=critical",
                                  "--icon=battery-caution", "Battery low",
                                  percent + "% left. Plug in the computer soon."];
            lowWarning.running = true;
        }
    }
    onPluggedInChanged: {
        if (!pluggedIn) return;
        warned = false;
        if (warning !== "")
            Quickshell.execDetached(["busctl", "--user", "call", "org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                                     "org.freedesktop.Notifications", "CloseNotification", "u", warning]);
        warning = "";
    }

    Process {
        id: lowWarning
        stdout: StdioCollector {
            onStreamFinished: root.warning = /^[0-9]+$/.test(text.trim()) ? text.trim() : ""
        }
    }
}
