pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "printers.js" as Parse

// Printers, through the printing system (CUPS): the ones added and the ones
// found on the network or over USB, the default, print jobs, and setting
// printing up. Read with lpstat and lpoptions (printers.js reads what they
// say). Your default is yours (lpoptions -d); adding, removing and resuming
// printers is lpadmin and cupsenable, which CUPS lets administrators (the
// wheel group) use without a password. Installing CUPS itself goes through
// Kirkshell's helper (share/kirkshell-admin, over pkexec).
Singleton {
    id: root

    property bool installed: false
    property bool running: false
    property string defaultName: ""
    property var printers: []
    property var jobs: []
    property bool loaded: false
    property bool busy: false
    property string error: ""
    // a word after something was done ("A test page is on its way…")
    property string message: ""
    // Settings > Printers is open: read again every few seconds
    property bool watching: false

    readonly property string helper: "/usr/local/lib/kirkshell/kirkshell-admin"
    // CUPS's own page, for printers that need a driver
    readonly property string webPage: "http://localhost:631/admin"

    onWatchingChanged: if (watching) load()

    // (asked again while reading: read once more right after)
    property bool readAgain: false
    function load() {
        if (reader.running) readAgain = true;
        else reader.running = true;
    }

    Timer {
        id: again
        interval: 4000
        onTriggered: if (root.watching) root.load()
    }

    // ---- changes, one at a time
    property var queue: []
    function run(what, command, said) {
        error = "";
        message = "";
        queue = queue.concat([{ what: what, command: command, said: said || "" }]);
        next();
    }
    function next() {
        if (changer.running || queue.length === 0) return;
        const job = queue[0];
        queue = queue.slice(1);
        busy = true;
        changer.what = job.what;
        changer.said = job.said;
        changer.command = ["timeout", "180"].concat(job.command);
        changer.running = true;
    }

    function setDefault(p) {
        run("default", ["lpoptions", "-d", p.name]);
    }
    function testPage(p) {
        run("test", ["lp", "-d", p.name, "-t", "Test page", "/usr/share/cups/data/testprint"],
            "A test page is on its way to " + p.text + ".");
    }
    function resume(p) {
        run("resume", ["sh", "-c", 'cupsenable -- "$1" && cupsaccept -- "$1"', "sh", p.name]);
    }
    // A printer found on the network (or over USB), added for good: one
    // that prints without a driver (most from the last ten years)
    function add(p) {
        const command = ["lpadmin", "-p", p.name, "-E", "-v", p.uri, "-m", "everywhere", "-D", p.text];
        if (p.location !== "") command.push("-L", p.location);
        run("add", command, p.text + " is added.");
    }
    function remove(p) {
        run("remove", ["lpadmin", "-x", p.name]);
    }
    function cancel(job) {
        run("cancel", ["cancel", job.id]);
    }
    // install the printing system and turn it on (asks for an administrator's
    // password)
    function setUp() {
        run("setup", ["pkexec", helper, "printing"], "Printing is set up.");
    }
    function openWebPage() {
        Quickshell.execDetached(["xdg-open", webPage]);
    }

    Process {
        id: reader
        environment: ({ LC_ALL: "C" })
        // (each lpstat or lpoptions waits about a second for printers on the
        // network, so the printers' details are asked for all at once)
        command: ["sh", "-c", `
            command -v lpstat >/dev/null 2>&1 || exit 0
            echo installed
            lpstat -r 2>/dev/null | grep -q "is running" || exit 0
            echo running
            (printf 'default\\t%s\\n' "$(lpstat -d 2>/dev/null | sed -n 's/^system default destination: //p')") &
            lpstat -l -e 2>/dev/null | {
                while read -r name type uri dev; do
                    [ -n "$name" ] || continue
                    printf 'dest\\t%s\\t%s\\t%s\\n' "$name" "$type" "$dev"
                    (printf 'opts\\t%s\\t%s\\n' "$name" "$(lpoptions -p "$name" 2>/dev/null | head -n 1)") &
                done
                wait
            }
            lpstat -o 2>/dev/null | sed 's/^/job\\t/'
            wait
        `]
        stdout: StdioCollector {
            onStreamFinished: {
                const r = Parse.parse(text);
                root.installed = r.installed;
                root.running = r.running;
                root.defaultName = r.defaultName;
                root.printers = r.printers;
                root.jobs = r.jobs;
                root.loaded = true;
            }
        }
        onExited: {
            if (root.readAgain) {
                root.readAgain = false;
                Qt.callLater(() => reader.running = true);
            } else {
                again.restart();
            }
        }
    }

    Process {
        id: changer
        property string what: ""
        property string said: ""
        environment: ({ LC_ALL: "C" })
        stderr: StdioCollector { id: changerErr }
        onExited: code => {
            root.busy = false;
            const text = changerErr.text.trim();
            if (code === 0) {
                root.message = said;
            } else if (what === "setup" && code === 127 && /kirkshell-admin/.test(text) && /No such file/.test(text)) {
                root.error = "Kirkshell's helper is missing. Run kirkshell update in Konsole, then try again.";
            } else if (/No authentication agent/.test(text)) {
                root.error = "Kirkshell's password prompt isn't running. Log out and back in, then try again.";
            } else if (what === "setup" && (code === 126 || code === 127)) {
                // (no password given: nothing to say)
            } else if (/Forbidden|not authorized|Unauthorized/i.test(text)) {
                root.error = "Only an administrator can change printers.";
            } else if (code === 124) {
                root.error = "The printer didn't answer.";
            } else if (what === "add") {
                root.error = "This printer can't be added by itself (it may need a driver): use Other Printers.";
            } else {
                const last = text.split("\n").pop().replace(/^[a-z]+: /, "");
                root.error = last !== "" ? last : "That didn't work.";
            }
            root.load();
            root.next();
        }
    }
}
