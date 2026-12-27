import QtQuick
import Quickshell
import Quickshell.Io

// This computer's updates, as backend.py says (it's kirki's, in /usr/share/kirkus/system-update), and what's asked
// of it. The Updates pages share one, Kirkus.computer: it runs while one of them is in use (from when it's first
// shown until it goes with its window).
Scope {
    id: root

    // What to show. backend.py explains each part, at Backend.now, card and versions
    property var now: null
    // (its keys in quotes: Kirkshell's line icons test takes what follows a name: for an icon's)
    readonly property var card: now ? now.card : ({ "name": "checking", "heading": "", "body": "" })
    property var versions: []
    property var history: []
    // The version whose notes are open on Versions
    property string openVersion: ""

    // The pages using it
    property var users: []
    // What was asked before it had started
    property var waiting: []

    // An update's output came in: whole lines, from its start if `fresh`
    signal output(var lines, bool fresh)
    // Something asked for with `ask` is done ("arch")
    signal done(string what)

    function use(page) {
        if (users.indexOf(page) < 0) users = users.concat([page]);
    }

    function leave(page) {
        users = users.filter(p => p && p !== page);
    }

    function ask(what, more) {
        const line = JSON.stringify(Object.assign({ do: what }, more || {})) + "\n";
        if (program.processId) program.write(line);
        else if (program.running) waiting = waiting.concat([line]);
    }

    function read(line) {
        let said;
        try {
            said = JSON.parse(line);
        } catch (e) {
            console.warn("backend.py:", line);
            return;
        }
        if (said.versions) versions = said.versions;
        if (said.history) history = said.history;
        if (said.now) now = said.now;
        if (said.log) output(said.log, said.fresh);
        if (said.done) done(said.done);
    }

    Process {
        id: program
        running: root.users.length > 0
        stdinEnabled: true
        command: ["python3", "-I", "/usr/share/kirkus/system-update/backend.py"]
        stdout: SplitParser { onRead: line => root.read(line) }
        // (what it said last time is old news)
        onRunningChanged: if (running) {
            root.now = null;
            root.versions = [];
            root.history = [];
        } else {
            root.waiting = [];
        }
        onStarted: {
            for (const line of root.waiting) write(line);
            root.waiting = [];
        }
        onExited: code => {
            if (root.users.length > 0) console.warn("backend.py stopped by itself:", code);
        }
    }
}
