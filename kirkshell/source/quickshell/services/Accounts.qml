pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The people who use this computer: their names, pictures, kind of account
// and passwords. Read and changed through AccountsService (busctl); a
// person's own name and picture need no password, the rest asks for an
// administrator's. Passwords and new accounts go through Kirkshell's helper
// (share/kirkshell-admin, over pkexec), which hands the password to the
// system's chpasswd on stdin, so it is never on a command line; your own
// password asks for your current one, like passwd.
Singleton {
    id: root

    // [{ path, uid, login, name, admin, picture ("" for none), me }], you first
    property var users: []
    readonly property var me: users.find(u => u.me) || null
    readonly property int admins: users.filter(u => u.admin).length
    property bool loaded: false
    // (changes each time the accounts are read, so pictures are read again)
    property int version: 0
    // AccountsService answered
    property bool available: true
    property bool busy: false
    property string error: ""
    // what was done last, for a word on the page ("password": your password
    // was changed)
    property string done: ""
    // Automatic login: whether the login screen is SDDM, and whom it logs in
    property bool sddm: false
    property string autoLogin: ""

    readonly property string helper: "/usr/local/lib/kirkshell/kirkshell-admin"
    readonly property string bus: "org.freedesktop.Accounts"

    function load() {
        if (!reader.running) reader.running = true;
    }

    // ---- changes (one at a time; each reads everything again after)
    property var queue: []
    function run(what, command, input, then) {
        error = "";
        done = "";
        queue = queue.concat([{ what: what, command: command, input: input || "", then: then || null }]);
        next();
    }
    function next() {
        if (changer.running || queue.length === 0) return;
        const job = queue[0];
        queue = queue.slice(1);
        busy = true;
        changer.what = job.what;
        changer.input = job.input;
        changer.then = job.then;
        changer.command = job.command;
        changer.running = true;
    }
    function call(user, method, signature, args) {
        return ["busctl", "--system", "--timeout=300", "call", bus, user.path, "org.freedesktop.Accounts.User",
                method, signature].concat(args);
    }

    function setName(user, name) {
        run("name", call(user, "SetRealName", "s", [name]));
    }
    function setAdmin(user, admin) {
        run("type", call(user, "SetAccountType", "i", [admin ? "1" : "0"]));
    }
    // a square picture file, or "" for none. Your own also goes in
    // ~/.face.icon if you have one (the login screen may show that first),
    // or, taken away, ~/.face.icon and ~/.face are renamed *.old.
    function setPicture(user, file) {
        const face = !user.me ? null : file !== ""
            ? ["sh", "-c", '[ ! -e "$HOME/.face.icon" ] || cp -f -- "$1" "$HOME/.face.icon"', "sh", file]
            : ["sh", "-c", 'for f in "$HOME/.face.icon" "$HOME/.face"; do [ ! -e "$f" ] || mv -f -- "$f" "$f.old"; done'];
        run("picture", call(user, "SetIconFile", "s", [file]), "", face);
    }
    function setPassword(user, password) {
        if (user.me) run("password", ["pkexec", helper, "mypassword"], password + "\n");
        else run("password", ["pkexec", helper, "password", user.login], password + "\n");
    }
    function addUser(login, name, admin, password) {
        run("add", ["pkexec", helper, "adduser", login, admin ? "admin" : "standard", name], password + "\n");
    }
    function removeUser(user, files) {
        run("remove", ["busctl", "--system", "--timeout=300", "call", bus, "/org/freedesktop/Accounts",
                       "org.freedesktop.Accounts", "DeleteUser", "xb", String(user.uid), files ? "true" : "false"]);
    }
    function setAutoLogin(on) {
        run("autologin", ["pkexec", helper, "autologin", on ? "on" : "off"]);
    }

    // a user name from a full name: "Kirk Smith" -> "kirk"
    function loginFrom(name) {
        const first = String(name).trim().split(/\s+/)[0] || "";
        return first.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/[^a-z0-9_-]/g, "").replace(/^[^a-z_]+/, "").slice(0, 32);
    }
    function validLogin(login) {
        return /^[a-z_][a-z0-9_-]{0,31}$/.test(login) && !users.some(u => u.login === login);
    }

    Process {
        id: reader
        environment: ({ LC_ALL: "C" })
        command: ["sh", "-c", `
            bus=org.freedesktop.Accounts
            list=$(busctl --system --json=short call $bus /org/freedesktop/Accounts $bus ListCachedUsers) || exit 3
            mine=$(busctl --system --json=short call $bus /org/freedesktop/Accounts $bus FindUserByName s "$USER")
            for p in $(printf '%s %s' "$mine" "$list" | grep -o '/org/freedesktop/Accounts/User[0-9]*' | awk '!seen[$0]++'); do
                # (the picture only if it is there: AccountsService names
                # ~/.face for everyone)
                icon=$(busctl --system get-property $bus "$p" $bus.User IconFile 2>/dev/null | sed -n 's/^s "\\(.*\\)"$/\\1/p')
                [ -n "$icon" ] && [ -r "$icon" ] && [ -s "$icon" ] || icon=""
                printf 'user\\t%s\\t%s\\t%s\\n' "$p" "$icon" "$(busctl --system --json=short call $bus "$p" org.freedesktop.DBus.Properties GetAll s $bus.User)"
            done
            # the login screen, and whom it logs in by itself (SDDM reads its
            # files in this order; the last User= wins)
            case $(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null) in
                */sddm.service) echo "sddm" ;;
            esac
            for f in /usr/lib/sddm/sddm.conf.d/*.conf /etc/sddm.conf.d/*.conf /etc/sddm.conf; do
                [ -r "$f" ] || continue
                awk '/^[ \\t]*\\[/ { inside = ($0 ~ /^[ \\t]*\\[Autologin\\]/) }
                     inside && /^[ \\t]*User[ \\t]*=/ { v = $0; sub(/^[^=]*=[ \\t]*/, "", v); sub(/[ \\t]*$/, "", v); print "auto\\t" v }' "$f"
            done
        `]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = [];
                let sddm = false, auto = "";
                for (const line of text.split("\n")) {
                    const f = line.split("\t");
                    if (f[0] === "sddm") sddm = true;
                    else if (f[0] === "auto") auto = f[1] || "";
                    else if (f[0] === "user" && f[3]) {
                        try {
                            const p = JSON.parse(f[3]).data[0];
                            const v = k => p[k] ? p[k].data : undefined;
                            if (v("SystemAccount")) continue;
                            list.push({
                                path: f[1],
                                uid: v("Uid"),
                                login: v("UserName") || "",
                                name: v("RealName") || "",
                                admin: v("AccountType") === 1,
                                picture: f[2] || "",
                                me: v("UserName") === Quickshell.env("USER")
                            });
                        } catch (e) {}
                    }
                }
                list.sort((a, b) => (b.me - a.me) || (a.name || a.login).localeCompare(b.name || b.login));
                root.users = list;
                root.version++;
                root.sddm = sddm;
                root.autoLogin = auto;
                root.loaded = true;
            }
        }
        onExited: code => root.available = code !== 3
    }

    Process {
        id: changer
        property string what: ""
        property string input: ""
        property var then: null
        stdinEnabled: true
        environment: ({ LC_ALL: "C" })
        stderr: StdioCollector { id: changerErr }
        onStarted: {
            if (input !== "") write(input);
            stdinEnabled = false;
        }
        onExited: code => {
            root.busy = false;
            stdinEnabled = true;
            const text = changerErr.text.trim();
            const helperMissing = code === 127 && text.indexOf("kirkshell-admin") >= 0 && /No such file/.test(text);
            if (code === 0) {
                root.done = what;
                if (then) Quickshell.execDetached(then);
            } else if (helperMissing) {
                root.error = "Kirkshell's helper is missing. Run kirkshell update in Konsole, then try again.";
            } else if (/No authentication agent|Interactive authentication required/.test(text)) {
                root.error = "Kirkshell's password prompt isn't running. Log out and back in, then try again.";
            } else if (code === 126 || code === 127 || /access denied|not authorized|dismissed|cancel/i.test(text)) {
                // (no password given: nothing to say)
            } else {
                const last = text.split("\n").pop().replace(/^Call failed: /, "");
                root.error = last !== "" ? last : "That didn't work.";
            }
            if (what === "picture" || what === "name") User.reload();
            root.load();
            root.next();
        }
    }
}
