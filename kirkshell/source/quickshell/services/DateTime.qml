pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The computer's time zone and clock: systemd keeps them (timedatectl).
// Changing them asks for an administrator's password (Kirkshell's own
// prompt), which is then remembered for a few minutes.
Singleton {
    id: root

    property string timeZone: ""
    // the clock is set from the internet (NTP), and whether that can be done
    property bool automatic: false
    property bool canAutomatic: true
    property bool synced: false
    // every time zone ("Europe/Berlin")
    property var zones: []
    property bool loaded: false
    // timedatectl answered (it needs systemd's timedated)
    property bool available: true
    property bool busy: false
    property string error: ""

    function load() {
        if (!reader.running) reader.running = true;
        if (zones.length === 0 && !zoneReader.running) zoneReader.running = true;
    }

    // "America/Argentina/Buenos_Aires" -> "America / Argentina / Buenos Aires"
    function zoneName(zone) {
        return String(zone).split("/").map(p => p.replace(/_/g, " ")).join(" / ");
    }

    function setTimeZone(zone) {
        if (zone !== timeZone) run(["timedatectl", "set-timezone", zone], true);
    }
    function setAutomatic(on) {
        run(["timedatectl", "set-ntp", on ? "true" : "false"], false);
    }
    // date "2026-12-23", time "13:45" or "13:45:10"
    function setTime(date, time) {
        if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || !/^\d{1,2}:\d{2}(:\d{2})?$/.test(time)) {
            error = "Write the date like 2026-12-31 and the time like 13:45.";
            return;
        }
        run(["timedatectl", "set-time", date + " " + (time.split(":").length === 2 ? time + ":00" : time)], false);
    }

    property bool zoneChanging: false
    function run(command, zone) {
        if (busy) return;
        busy = true;
        error = "";
        zoneChanging = zone;
        changer.command = command;
        changer.running = true;
    }

    Process {
        id: reader
        command: ["timedatectl", "show"]
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector {
            onStreamFinished: {
                const v = {};
                for (const line of text.split("\n")) {
                    const i = line.indexOf("=");
                    if (i > 0) v[line.slice(0, i)] = line.slice(i + 1);
                }
                root.timeZone = v.Timezone || "";
                root.automatic = v.NTP === "yes";
                root.canAutomatic = v.CanNTP !== "no";
                root.synced = v.NTPSynchronized === "yes";
                root.loaded = v.Timezone !== undefined;
            }
        }
        onExited: code => root.available = code === 0
    }

    Process {
        id: zoneReader
        command: ["timedatectl", "list-timezones", "--no-pager"]
        stdout: StdioCollector {
            onStreamFinished: root.zones = text.split("\n").map(l => l.trim()).filter(l => l !== "")
        }
    }

    Process {
        id: changer
        environment: ({ LC_ALL: "C" })
        stderr: StdioCollector { id: changerErr }
        onExited: code => {
            root.busy = false;
            const text = changerErr.text.trim();
            // (no password given: nothing to say)
            if (code !== 0 && !/access denied|not authorized|cancel/i.test(text))
                root.error = text.replace(/^Failed to /, "Could not ").split("\n")[0] || "That didn't work.";
            // the shell's own clocks follow the new time zone
            if (code === 0 && root.zoneChanging) Date.timeZoneUpdated();
            root.load();
        }
    }
}
