pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// kirki, as the shell sees it: its version and system software, and how its updates stand. The panel and Quick
// Settings follow an update through the files kirk-update writes, without a program or a clock: /run/kirkus/status
// (its progress) and restart-needed, and /var/lib/kirkus/newest (the version automatic updates would install, which
// kirk-auto-update writes as it checks). /run/kirkus/restored is a snapshot restored (kirk-snapshots), which comes
// back as the computer restarts. The Updates pages get more from backend.py (computer).
Singleton {
    id: root

    // (tests: a folder standing in for /, as for kirk-update and backend.py)
    readonly property string top: Quickshell.env("KIRK_TEST_ROOT") || ""

    // ---- This computer's kirki
    property var release: ({})
    property var config: ({})
    readonly property string version: release.VERSION || ""
    // On kirkus, a version has the packages of one day of Arch Linux's, unless the computer is in Arch mode. Arch
    // Linux ARM's old packages aren't kept, so kirki is always as in that mode.
    readonly property string archDate: ""
    readonly property bool archMode: true
    // With the newest changes from GitHub (kirk-update --main)
    readonly property bool unreleased: (release.SOURCE || "").startsWith("main")

    // ---- How an update stands: "running", "restart" (to finish one, or a snapshot restored), "ready" (a new
    // version can be installed) or "" (nothing to say). The page of Settings that says more.
    readonly property string update: running ? "running" : restartNeeded || restored !== "" ? "restart" : newest !== "" ? "ready" : ""
    readonly property string text: update === "running" ? title + "…"
        : update === "restart" ? (restored !== "" ? "Restart to finish restoring a snapshot" : "Restart to finish updating")
        : update === "ready" ? `kirki ${newest} is ready` : ""
    readonly property string page: update === "restart" && restored !== "" ? "snapshots" : "updates"

    // While one runs: what it is ("Updating to kirki 26.12.31"), the step it's on, and how far it is (0 to 1, or -1
    // when there's no telling)
    property var status: ({})
    property bool alive: false
    readonly property bool running: status.STATE === "starting" || (status.STATE === "running" && alive)
    readonly property string title: status.STATE === "starting" ? "Starting" : status.TITLE || "Updating"
    readonly property int stepNo: parseInt(status.STEP_NO) || 0
    readonly property int steps: parseInt(status.STEPS) || 0
    readonly property string step: running && stepNo > 0 && steps > 0 && status.STEP ? `Step ${stepNo} of ${steps}: ${status.STEP}` : ""
    readonly property real progress: running && stepNo > 0 && steps > 0 ? Math.min(1, (stepNo - 0.5) / steps) : -1

    property bool restartNeeded: false
    // The newest version, if it's newer than this one
    property string newestSeen: ""
    readonly property string newest: newestSeen !== "" && version !== "" && newer(newestSeen, version) ? newestSeen : ""

    // A snapshot restored, by its name ("2026-12-24_05-38-01"), until the restart that brings it back
    property string restored: ""
    // Whether it was started from a snapshot in the boot menu: a restart brings the usual system back
    property bool booted: false
    // Nothing can be updated then: it would be lost (kirk-update says no too)
    readonly property bool fleeting: restored !== "" || booted

    // The Updates pages' backend.py: it runs while one of them is in use
    readonly property Computer computer: Computer {}

    // A command of kirki's own as root (kirk-snapshots, kirk-firewall), through pkexec: polkit asks for the password.
    // (tests: a pretend computer's stand-ins, tools/pretend-updates.sh)
    readonly property string bin: Quickshell.env("KIRK_TEST_BIN") || "/usr/local/bin"
    readonly property string pkexec: Quickshell.env("KIRK_TEST_PKEXEC") || "pkexec"
    function asRoot(program, args) {
        return [pkexec, bin + "/" + program].concat(args);
    }

    // What went wrong when it ran: "" if nobody gave the password (pkexec's 126 and 127), else the last thing it said
    function failure(code, said, otherwise) {
        if (/No authentication agent/.test(said)) return "Kirkshell's password prompt isn't running. Log out and back in, then try again.";
        if (code === 126 || (code === 127 && !/No such file/.test(said))) return "";
        return String(said).trim().split("\n").pop() || otherwise;
    }

    // Whether version a is newer than b ("26.12.31" > "26.12.24.2")
    function newer(a, b) {
        const order = v => String(v).split(".").concat("0").slice(0, 4).reduce((n, part) => n * 1000 + (parseInt(part) || 0), 0);
        return order(a) > order(b);
    }

    // KEY=value lines, as an object
    function keys(text) {
        const found = {};
        for (const line of String(text).split("\n")) {
            const m = line.match(/^\s*([A-Za-z_][A-Za-z0-9_]*)=(.*)$/);
            if (m) found[m[1]] = m[2].trim().replace(/^"(.*)"$/, "$1").replace(/^'(.*)'$/, "$1");
        }
        return found;
    }

    // Look again whether an update that says it's running still is (it can't say so if it was stopped)
    function recheck() {
        statusFile.reload();
    }

    FileView {
        path: root.top + "/etc/kirk-release"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.release = root.keys(text())
        onLoadFailed: root.release = ({})
    }

    FileView {
        path: root.top + "/etc/kirk-update.conf"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.config = root.keys(text())
        onLoadFailed: root.config = ({})
    }

    FileView {
        id: statusFile
        path: root.top + "/run/kirkus/status"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const s = root.keys(text());
            // (the service takes over from "starting" in a few seconds, or never)
            const started = parseInt(s.STARTED) || 0;
            if (s.STATE === "starting" && Date.now() / 1000 - started > 90) s.STATE = "";
            root.status = s;
            if (s.STATE === "starting") stale.restart();
            if (s.STATE === "running" && /^[0-9]+$/.test(s.PID || "")) {
                process.path = "/proc/" + s.PID + "/stat";
                process.reload();
            } else {
                root.alive = false;
            }
        }
        onLoadFailed: root.status = ({})
    }
    // whether the update that says it's running is
    FileView {
        id: process
        printErrors: false
        onLoaded: root.alive = root.status.STATE === "running"
        onLoadFailed: root.alive = false
    }
    Timer {
        id: stale
        interval: 91000
        onTriggered: statusFile.reload()
    }

    FileView {
        path: root.top + "/run/kirkus/restart-needed"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.restartNeeded = true
        onLoadFailed: root.restartNeeded = false
    }

    FileView {
        path: root.top + "/run/kirkus/restored"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const name = text().trim().split("\n")[0];
            root.restored = /^[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}-[0-9]{2}-[0-9]{2}$/.test(name) ? name : "";
        }
        onLoadFailed: root.restored = ""
    }

    FileView {
        path: root.top + "/proc/cmdline"
        watchChanges: true      // (only a pretend computer's changes: tools/pretend-updates.sh)
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.booted = text().includes("timeshift-btrfs/snapshots/")
    }

    FileView {
        path: root.top + "/var/lib/kirkus/newest"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const v = text().trim().split("\n")[0];
            root.newestSeen = /^[0-9]{2}\.[0-9]{2}\.[0-9]{2}(\.[0-9]+)?$/.test(v) ? v : "";
        }
        onLoadFailed: root.newestSeen = ""
    }
}
