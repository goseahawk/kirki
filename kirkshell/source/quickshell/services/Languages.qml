pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The language apps show their words in, and the formats of dates, times,
// numbers and money. Kept where Plasma keeps them (plasma-localerc:
// Translations LANGUAGE, Formats LANG), and handed to apps as LANGUAGE and
// LANG when Kirkshell starts (bin/kirkshell-start). Formats need the
// computer to have the language made (/etc/locale.gen): Kirkshell's helper
// does that, after an administrator's password.
Singleton {
    id: root

    // [{ name: "de_DE.UTF-8", qt: "de_DE", text, keywords }], the UTF-8 ones
    // of /usr/share/i18n/SUPPORTED, by name
    property var locales: []
    // the ones the computer has made ("de_de.utf8", as locale -a says, lower case)
    property var made: []
    // saved: plasma-localerc's (or "" for the computer's own)
    property string language: ""
    property string formats: ""
    // what this session started with
    readonly property string sessionLanguage: (Quickshell.env("LANGUAGE") || "").split(":")[0]
    readonly property string sessionFormats: Quickshell.env("LANG") || ""
    readonly property string startLanguage: sessionLanguage !== "" ? sessionLanguage
        : bare(Quickshell.env("LC_MESSAGES") || sessionFormats)
    // what is in use, or will be from the next login
    readonly property string currentLanguage: language !== "" ? bare(language.split(":")[0]) : startLanguage
    readonly property string currentFormats: formats !== "" ? formats : sessionFormats
    readonly property bool changed: loaded && (bare(currentLanguage) !== bare(startLanguage)
                                               || norm(currentFormats) !== norm(sessionFormats))
    property bool loaded: false
    property bool busy: false
    property string error: ""

    // "de_DE.UTF-8@euro" -> "de_DE" (what Qt and LANGUAGE use)
    function bare(name) {
        return String(name || "").replace(/\..*$/, "").replace(/@.*$/, "");
    }
    // "de_DE.UTF-8" -> "de_de.utf8", as locale -a writes it
    function norm(name) {
        return String(name || "").replace(/\.utf-?8/i, ".utf8").toLowerCase();
    }
    function isMade(name) {
        return made.indexOf(norm(name)) >= 0;
    }
    function find(name) {
        const n = norm(name);
        return locales.find(l => norm(l.name) === n) || null;
    }
    function textOf(name) {
        const l = find(name) || locales.find(l => l.qt === bare(name));
        if (l) return l.text;
        const q = Qt.locale(bare(name));
        return q.nativeLanguageName !== "" ? q.nativeLanguageName : name;
    }

    // a few examples of a format: dates, times, numbers, money
    function sample(name, now) {
        const q = Qt.locale(bare(name));
        return now.toLocaleDateString(q, Locale.LongFormat) + "  ·  " +
               now.toLocaleTimeString(q, Locale.ShortFormat) + "  ·  " +
               Number(1234567.89).toLocaleString(q, "f", 2) + "  ·  " +
               Number(1234.5).toLocaleCurrencyString(q);
    }

    function load() {
        if (!reader.running) reader.running = true;
    }

    function setLanguage(qt) {
        error = "";
        language = qt;
        saver.command = ["kwriteconfig6", "--file", "plasma-localerc", "--group", "Translations", "--key", "LANGUAGE", "--", qt];
        saver.running = true;
    }

    // the computer makes the language first, if it hasn't
    property string pendingFormats: ""
    function setFormats(name) {
        error = "";
        if (isMade(name)) {
            saveFormats(name);
            return;
        }
        busy = true;
        pendingFormats = name;
        maker.command = ["pkexec", "/usr/local/lib/kirkshell/kirkshell-admin", "locale", name];
        maker.running = true;
    }
    function saveFormats(name) {
        formats = name;
        // one choice for all formats, as plasma-localerc's LANG; Plasma's
        // separate ones go
        formatSaver.command = ["sh", "-c",
            'kwriteconfig6 --file plasma-localerc --group Formats --key LANG -- "$1" || exit 1; ' +
            'for k in LC_NUMERIC LC_TIME LC_MONETARY LC_MEASUREMENT LC_COLLATE LC_CTYPE LC_ADDRESS LC_NAME LC_PAPER LC_TELEPHONE; do ' +
            'kwriteconfig6 --file plasma-localerc --group Formats --key "$k" --delete; done', "sh", name];
        formatSaver.running = true;
    }

    Process {
        id: reader
        environment: ({ LC_ALL: "C" })
        command: ["sh", "-c", `
            d=/usr/share/i18n
            # each one's name, and its source file (de_DE.UTF-8: de_DE)
            list=$(awk '$2 == "UTF-8" { f = $1; sub(/\\.UTF-8/, "", f); print $1 "\\t" f }' "$d/SUPPORTED" 2>/dev/null)
            printf '%s\\n' "$list" | awk -F '\\t' 'NF { print "loc\\t" $1 }'
            # their names in English, from their source files
            files=$(printf '%s\\n' "$list" | cut -f 2)
            cd "$d/locales" 2>/dev/null && grep -E -H '^(language|territory)[[:space:]]' $files 2>/dev/null |
                sed -E 's/^([^:]+):(language|territory)[[:space:]]+"(.*)"[[:space:]]*$/name\\t\\1\\t\\2\\t\\3/'
            locale -a 2>/dev/null | while read -r m; do printf 'made\\t%s\\n' "$m"; done
            printf 'cfg\\tLANGUAGE\\t%s\\n' "$(kreadconfig6 --file plasma-localerc --group Translations --key LANGUAGE 2>/dev/null)"
            printf 'cfg\\tLANG\\t%s\\n' "$(kreadconfig6 --file plasma-localerc --group Formats --key LANG 2>/dev/null)"
        `]
        stdout: StdioCollector {
            onStreamFinished: {
                const names = [], english = {}, made = [];
                for (const line of text.split("\n")) {
                    const f = line.split("\t");
                    if (f[0] === "loc" && f[1]) names.push(f[1]);
                    else if (f[0] === "name" && f.length >= 4) {
                        english[f[1]] = english[f[1]] || {};
                        english[f[1]][f[2]] = f[3];
                    } else if (f[0] === "made" && f[1]) made.push(f[1].toLowerCase());
                    else if (f[0] === "cfg" && f[1] === "LANGUAGE") root.language = (f[2] || "").trim();
                    else if (f[0] === "cfg" && f[1] === "LANG") root.formats = (f[2] || "").trim();
                }
                const list = [];
                for (const n of names) {
                    const file = n.replace(/\.UTF-8/, "");
                    const variant = file.indexOf("@") > 0 ? file.slice(file.indexOf("@") + 1) : "";
                    const qt = root.bare(n);
                    const e = english[file] || {};
                    const q = Qt.locale(qt);
                    const native = q.name === qt || q.name.split("_")[0] === qt.split("_")[0] ? q.nativeLanguageName : "";
                    let text = e.language || native || qt;
                    const where = [e.territory, variant ? variant.charAt(0).toUpperCase() + variant.slice(1) : ""].filter(s => s).join(", ");
                    if (where !== "") text += " (" + where + ")";
                    if (native !== "" && native.toLowerCase() !== (e.language || "").toLowerCase()) text += " · " + native;
                    list.push({ name: n, qt: qt, text: text, keywords: n + " " + (q.nativeTerritoryName || "") });
                }
                list.sort((a, b) => a.text.localeCompare(b.text));
                root.locales = list;
                root.made = made;
                root.loaded = true;
            }
        }
    }

    Process {
        id: saver
        onExited: code => {
            if (code !== 0) root.error = "Could not save the language.";
        }
    }

    Process {
        id: formatSaver
        onExited: code => {
            if (code !== 0) root.error = "Could not save the formats.";
            root.load();
        }
    }

    Process {
        id: maker
        stderr: StdioCollector { id: makerErr }
        onExited: code => {
            root.busy = false;
            const name = root.pendingFormats;
            root.pendingFormats = "";
            if (code === 0) {
                root.made = root.made.concat([root.norm(name)]);
                root.saveFormats(name);
            } else if (code === 127 && makerErr.text.indexOf("kirkshell-admin") >= 0 && makerErr.text.indexOf("No such file") >= 0) {
                root.error = "Kirkshell's helper is missing. Run kirkshell update in Konsole, then try again.";
            } else if (/No authentication agent/.test(makerErr.text)) {
                root.error = "Kirkshell's password prompt isn't running. Log out and back in, then try again.";
            } else if (code !== 126 && code !== 127) {
                root.error = makerErr.text.trim().split("\n").pop() || "Could not add the language to the computer.";
            }
            // (126/127: the password wasn't given)
        }
    }
}
