import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.settings

// Snapshots: the copies of the system Timeshift takes on Btrfs (each day and week, and kirki's before each update),
// to put the computer back as it was. kirk-snapshots does the work as root, through pkexec: listing them asks for no
// password, the rest for an administrator's. A snapshot restored comes back as the computer restarts.
SettingsPage {
    id: page

    title: "Snapshots"
    description: "A snapshot is the system as it was at one time: its software and settings, but not your files. If something stops working, put the system back as it was before."

    // What kirk-snapshots list said: "" until it has, ok, nobtrfs (not on Btrfs) or none (no Timeshift); Timeshift's
    // own snapshots (daily, weekly, off) and how many it keeps; the snapshots, newest first ({ name, when, tags,
    // comment })
    property string found: ""
    // the snapshot the computer was started from (from the boot menu), if it was
    property string booted: ""
    property string schedule: "daily"
    property int days: 0
    property int weeks: 0
    property var snapshots: []
    // The snapshot open in the list (its name), what's being done to it or the rest ("take", "delete", "restore",
    // "schedule"), and what went wrong last
    property string open: ""
    property string doing: ""
    property string doingTo: ""
    property string error: ""

    readonly property bool usable: found === "ok"

    onShown: load()

    function load() {
        if (!lister.running) lister.running = true;
    }

    function read(text) {
        const said = {};
        const list = [];
        for (const line of text.split("\n")) {
            const eq = line.indexOf("=");
            if (eq < 1) continue;
            const key = line.slice(0, eq), value = line.slice(eq + 1);
            if (key !== "snapshot") {
                said[key] = value;
                continue;
            }
            const f = value.split("\t");
            const m = (f[0] || "").match(/^([0-9]{4})-([0-9]{2})-([0-9]{2})_([0-9]{2})-([0-9]{2})-([0-9]{2})$/);
            if (m) list.push({ name: f[0], when: new Date(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +m[6]),
                               tags: (f[1] || "").split(" "), comment: f[2] || "" });
        }
        if (!said.state) return;      // (it didn't work: it says why, and the page keeps what it had)
        list.reverse();
        found = said.state;
        booted = said.booted || "";
        schedule = said.schedule || "daily";
        days = parseInt(said.days) || 0;
        weeks = parseInt(said.weeks) || 0;
        snapshots = list;
        if (!list.some(s => s.name === open)) open = "";
    }

    // Do something as root: take, delete NAME, restore NAME, schedule daily|weekly|off
    function run(what, to) {
        if (worker.running) return;
        error = "";
        doing = what;
        doingTo = to || "";
        worker.command = Kirkus.asRoot("kirk-snapshots", to ? [what, to] : [what]);
        worker.running = true;
    }

    // When it was taken: "Today, 08:00", "Yesterday, 19:47", "Tuesday, December 17, 19:47" (and the year, if it isn't
    // this one)
    function whenText(d) {
        const day = t => new Date(t.getFullYear(), t.getMonth(), t.getDate()).getTime();
        const days = Math.round((day(new Date()) - day(d)) / 86400000);
        const time = Qt.formatTime(d, Settings.timeFormat(false));
        if (days === 0) return "Today, " + time;
        if (days === 1) return "Yesterday, " + time;
        return Settings.dateText(d, d.getFullYear() === new Date().getFullYear() ? "dddd, MMMM d" : "dddd, MMMM d, yyyy") + ", " + time;
    }

    // The same in a sentence: "today at 08:00", "yesterday at 19:47", "Tuesday, December 17 at 19:47"
    function at(d) {
        const w = whenText(d), i = w.lastIndexOf(", ");
        return (w.startsWith("Today") || w.startsWith("Yesterday") ? w.charAt(0).toLowerCase() + w.slice(1, i) : w.slice(0, i))
            + " at " + w.slice(i + 2);
    }

    // What it is: its comment, in plain words, or what Timeshift took it as
    function whatText(s) {
        const c = s.comment;
        const m = c.match(/^Before restoring '([0-9]{4})-([0-9]{2})-([0-9]{2}) ([0-9]{2}):([0-9]{2})/);
        if (m) return "Before the snapshot from " + at(new Date(+m[1], +m[2] - 1, +m[3], +m[4], +m[5])) + " was restored";
        if (c === "Fresh install") return "When kirki was installed";
        if (c === "pacman: before package changes") return "Before system software was updated";
        if (c !== "") return c;
        if (s.tags.includes("M")) return "Monthly snapshot";
        if (s.tags.includes("W")) return "Weekly snapshot";
        if (s.tags.includes("D")) return "Daily snapshot";
        if (s.tags.includes("H")) return "Hourly snapshot";
        if (s.tags.includes("B")) return "Taken at startup";
        return "Taken by you";
    }

    function named(name) {
        return snapshots.find(s => s.name === name) || null;
    }

    function restore(s) {
        question.ask({
            title: `Restore the snapshot from ${at(s.when)}?`,
            text: s.name === booted
                ? "From the next restart, your computer starts from this snapshot every time: its software and settings for the whole computer. Your files stay as they are."
                  + "\n\nThe system it started before is kept as a snapshot too, so you can come back to it."
                : "When your computer restarts, its system goes back to how it was then: the software and settings for the whole computer. Your files stay as they are."
                  + "\n\nThe system as it is now is kept as a snapshot too, so you can come back to it.",
            yes: "Restore",
            run: () => page.run("restore", s.name)
        });
    }

    function remove(s) {
        question.ask({
            title: `Delete the snapshot from ${at(s.when)}?`,
            text: "You can't put the system back as it was then any more.",
            yes: "Delete",
            run: () => page.run("delete", s.name)
        });
    }

    Process {
        id: lister
        command: Kirkus.asRoot("kirk-snapshots", ["list"])
        stdout: StdioCollector {
            onStreamFinished: page.read(text)
        }
        stderr: StdioCollector {
            id: listerSaid
        }
        onExited: code => {
            // (after something that didn't work, what it said stays)
            if (code !== 0 && page.error === "") page.error = Kirkus.failure(code, listerSaid.text, "The snapshots couldn't be listed.");
        }
    }

    Process {
        id: worker
        stderr: StdioCollector {
            id: workerSaid
        }
        onExited: code => {
            const what = page.doing;
            page.doing = "";
            page.doingTo = "";
            if (code !== 0) page.error = Kirkus.failure(code, workerSaid.text, {
                take: "The snapshot wasn't taken.",
                delete: "The snapshot wasn't deleted.",
                restore: "The snapshot wasn't restored.",
                schedule: "The schedule wasn't changed."
            }[what] || "That didn't work.");
            page.load();
        }
    }

    Note {
        visible: page.error !== ""
        Layout.fillWidth: true
        Layout.leftMargin: 4
        text: page.error
        color: Theme.negative
    }

    // ---- A snapshot restored: it comes back as the computer restarts
    Card {
        visible: Kirkus.restored !== ""

        SettingRow {
            title: "Restart to finish restoring"
            note: {
                const s = page.named(Kirkus.restored);
                const when = s ? page.at(s.when) : "";
                return (s ? `The system goes back to how it was ${/^(today|yesterday)/.test(when) ? "" : "on "}${when}` : "The system goes back to how it was then")
                    + " when your computer restarts. Until then, it doesn't update.";
            }

            KButton {
                text: "Restart Now"
                primary: true
                onClicked: Session.showLogout("reboot")
            }
        }
    }

    // ---- Started from a snapshot, from the boot menu: restoring it keeps it
    Card {
        visible: page.booted !== "" && Kirkus.restored === "" && page.named(page.booted) !== null

        SettingRow {
            title: "Started from a snapshot"
            note: {
                const s = page.named(page.booted);
                const when = s ? page.at(s.when) : "";
                return `This is the system as it was ${/^(today|yesterday)/.test(when) ? "" : "on "}${when}. Your files stay, but what you change in the system now is gone when you restart. If everything works, restore this snapshot to keep it.`;
            }

            KButton {
                text: "Restore…"
                primary: true
                enabled: page.doing === ""
                onClicked: if (enabled) page.restore(page.named(page.booted))
            }
        }
    }

    // ---- Why there are none
    Card {
        visible: page.found === "nobtrfs" || page.found === "none"

        SettingRow {
            note: page.found === "nobtrfs" ? "Snapshots need the Btrfs file system, and this computer was installed without it."
                : "Timeshift, which takes the snapshots, isn't set up on this computer."
        }
    }

    // ---- Taking them
    Card {
        visible: page.usable

        ChoiceRow {
            title: "Automatic snapshots"
            note: (page.schedule === "daily" ? (page.days > 0 && page.weeks > 0 ? `The last ${page.days} days' and ${page.weeks} weeks' snapshots are kept.` : "The newest ones are kept.")
                 : page.schedule === "weekly" ? (page.weeks > 0 ? `The last ${page.weeks} weeks' snapshots are kept.` : "The newest ones are kept.")
                 : "")
                + (page.schedule === "off" ? "kirki still takes one before each update." : " kirki takes one before each update too.")
            enabled: page.doing === ""
            popupLayer: page.popupLayer
            value: page.doing === "schedule" ? page.doingTo : page.schedule
            options: [
                { value: "daily", text: "Every day" },
                { value: "weekly", text: "Every week" },
                { value: "off", text: "Off" }
            ]
            onActivated: v => {
                if (v !== page.schedule) page.run("schedule", v);
            }
        }
        SettingRow {
            title: "Take a snapshot now"
            note: page.doing === "take" ? "Taking a snapshot…" : "Before you change something that could go wrong."

            KButton {
                text: "Take Snapshot"
                enabled: page.doing === ""
                onClicked: if (enabled) page.run("take")
            }
        }
    }

    // ---- All of them
    Section {
        visible: page.usable || (page.found === "" && page.error === "")
        title: "All snapshots"
        note: page.found === "" ? "Loading…"
            : page.snapshots.length === 0 ? "There are none yet."
            : "Newest first. Click one to restore it or delete it. If your computer doesn't start, choose kirki snapshots in its boot menu."

        ListBox {
            id: list
            visible: page.snapshots.length > 0

            Repeater {
                model: page.snapshots

                Item {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool open: page.open === modelData.name
                    readonly property bool busy: page.doingTo === modelData.name

                    width: list.rowWidth
                    height: column.implicitHeight + 16

                    RowLine { first: row.index === 0 }
                    HoverRect {
                        anchors.fill: parent
                        anchors.margins: 2
                        hovered: rowMouse.containsMouse
                        pressed: rowMouse.pressed
                    }
                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: page.open = row.open ? "" : row.modelData.name
                    }

                    ColumnLayout {
                        id: column
                        x: 10
                        y: 8
                        width: parent.width - 20
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                KText {
                                    Layout.fillWidth: true
                                    text: page.whenText(row.modelData.when)
                                          + (Kirkus.restored === row.modelData.name ? "  ·  Comes back when you restart"
                                             : page.booted === row.modelData.name ? "  ·  Started from it" : "")
                                    font.weight: Kirkus.restored === row.modelData.name || page.booted === row.modelData.name ? Font.DemiBold : Font.Normal
                                }
                                KText {
                                    Layout.fillWidth: true
                                    text: page.whatText(row.modelData)
                                    color: Theme.textMuted
                                    font.pointSize: Theme.smallFontSize
                                }
                            }
                            LineIcon {
                                name: row.open ? "chevron-up" : "chevron-down"
                                size: 16
                                color: Theme.textMuted
                            }
                        }

                        // restoring it, deleting it
                        RowLayout {
                            visible: row.open
                            Layout.fillWidth: true
                            Layout.bottomMargin: 4
                            spacing: 8

                            KText {
                                visible: row.busy
                                Layout.fillWidth: true
                                text: page.doing === "restore" ? "Restoring…" : "Deleting…"
                                color: Theme.textMuted
                            }
                            KButton {
                                visible: !row.busy
                                text: "Restore…"
                                enabled: page.doing === ""
                                onClicked: if (enabled) page.restore(row.modelData)
                            }
                            KButton {
                                visible: !row.busy
                                text: "Delete…"
                                enabled: page.doing === "" && Kirkus.restored !== row.modelData.name && page.booted !== row.modelData.name
                                onClicked: if (enabled) page.remove(row.modelData)
                            }
                            Item { Layout.fillWidth: true }
                        }
                    }
                }
            }
        }
    }

    // ---- Everything else, in Timeshift's own window (which isn't in the launcher)
    Section {
        visible: page.usable
        title: "More"
        note: "To take snapshots of your home folder too, or to look at the files in a snapshot."

        KButton {
            text: "Open Timeshift"
            onClicked: Quickshell.execDetached(["timeshift-launcher"])
        }
    }

    Question { id: question }
}
