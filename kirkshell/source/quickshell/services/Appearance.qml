pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import "kconfig.js" as KConfig

// Colors, fonts, icons and the mouse pointer, for Kirkshell Settings.
//
// They are kept where Plasma keeps them (kdeglobals and kcminputrc), so KDE
// apps, GTK apps (through KDE's GTK settings helper) and Kirkshell all use
// them. A color scheme goes into kdeglobals the way System Settings puts it
// there (kconfig.js); then apps are told, and Hyprland reads its colors and
// fonts again.
Singleton {
    id: root

    // ---- What is set now (Theme reads kdeglobals)

    // The color scheme that was picked, or "" if none ever was (the shell is
    // dark and purple then)
    readonly property string pickedScheme: Theme.value("General", "ColorScheme", "")
    readonly property string scheme: {
        const s = Theme.dark ? darkScheme : lightScheme;
        return pickedScheme || (s ? s.id : "");
    }
    // "r,g,b", or "" for the color scheme's own
    readonly property string accent: Theme.value("General", "AccentColor", "")
    readonly property string font: Theme.value("General", "font", "Google Sans,10")
    readonly property string fixedFont: Theme.value("General", "fixed", "Hack,10")
    // (for Conflux, one name for all its colors)
    readonly property string iconTheme: IconTheme.used ? IconTheme.conflux : Theme.value("Icons", "Theme", "breeze")
    property string cursorTheme: "breeze_cursors"
    property int cursorSize: 24

    // The accent color the current scheme has of its own
    readonly property string schemeAccent: {
        const s = schemes.find(x => x.id === scheme);
        return s ? s.preview.selection : "";
    }

    // Light and dark mode: Kirkus Light and Kirkus Dark, or Breeze's when
    // the Kirkus ones aren't there
    function firstScheme(ids) {
        for (const id of ids) {
            const s = schemes.find(x => x.id === id);
            if (s) return s;
        }
        return null;
    }
    readonly property var lightSchemes: ["KirkusLight", "BreezeLight", "BreezeClassic"]
    readonly property var darkSchemes: ["KirkusDark", "BreezeDark"]
    readonly property var lightScheme: firstScheme(lightSchemes)
    readonly property var darkScheme: firstScheme(darkSchemes)

    function setMode(dark) {
        const s = dark ? darkScheme : lightScheme;
        if (s) applyColors(s.id, modeAccent(s.id));
        else failed(dark ? "No dark colors were found." : "No light colors were found.");
    }

    // The accent color light or dark mode (the color scheme with this id)
    // comes with: the one chosen, or Kirkshell's purple if there was no color
    // scheme yet and when changing to Kirkus from another one. "" is the
    // color scheme's own.
    function modeAccent(id) {
        const kirkus = /^Kirkus/;
        const change = pickedScheme === "" || (kirkus.test(id) && !kirkus.test(pickedScheme));
        return accent === "" && change ? KConfig.colorText(KConfig.color(String(Theme.purple))) : accent;
    }

    // ---- What there is to choose from (call load() first)

    // [{ id, name, path, preview: { window, view, text, selection, header } }]
    property var schemes: []
    // [{ id, name }], Conflux first
    property var iconThemes: []
    property var cursorThemes: []
    // Fixed width font families
    property var monoFonts: []
    property bool loaded: false

    signal failed(string message)

    function load() {
        if (!lister.running) lister.running = true;
        if (!cursorReader.running) cursorReader.running = true;
    }

    // "BreezeDark" -> "Breeze Dark"
    function spaced(id) {
        return id.replace(/([a-z])([A-Z])/g, "$1 $2");
    }

    Process {
        id: lister
        command: ["sh", "-c",
            'data() { printf "%s\\n" "${XDG_DATA_HOME:-$HOME/.local/share}"; ' +
            '  printf "%s\\n" "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" | tr ":" "\\n"; }; ' +
            // color schemes, with their text (the first of a name wins)
            'seen=" "; data | while IFS= read -r d; do for f in "$d"/color-schemes/*.colors; do ' +
            '  [ -f "$f" ] || continue; id=$(basename "$f" .colors); ' +
            '  case "$seen" in *" $id "*) continue ;; esac; seen="$seen$id "; ' +
            '  printf "\\036S\\t%s\\t%s\\n" "$id" "$f"; cat "$f"; done; done; ' +
            // icon and pointer themes
            '{ printf "%s\\n" "$HOME/.icons"; data | sed "s|\\$|/icons|"; } | while IFS= read -r d; do ' +
            '  for t in "$d"/*/; do t=${t%/}; id=${t##*/}; [ -d "$t" ] || continue; name=""; ' +
            '    if [ -f "$t/index.theme" ]; then name=$(sed -n "s/^Name=//p" "$t/index.theme" | head -n 1); ' +
            '      if grep -q "^Directories=" "$t/index.theme" && ! grep -qi "^Hidden=true" "$t/index.theme"; then ' +
            '        printf "\\036I\\t%s\\t%s\\n" "$id" "${name:-$id}"; fi; fi; ' +
            '    [ -d "$t/cursors" ] && ! grep -qis "^Hidden=true" "$t/index.theme" && printf "\\036C\\t%s\\t%s\\n" "$id" "${name:-$id}"; ' +
            '  done; done; ' +
            // fixed width fonts
            'fc-list :spacing=mono family 2>/dev/null | cut -d, -f1 | sort -u | sed "s/^/\\x1eM\\t/"']
        stdout: StdioCollector {
            onStreamFinished: root.parseLists(text)
        }
    }

    function parseLists(text) {
        const schemeList = [], icons = [], cursors = [], mono = [];
        const seenIcons = {}, seenCursors = {};
        for (const record of text.split("\x1e")) {
            if (record === "") continue;
            const nl = record.indexOf("\n");
            const head = (nl >= 0 ? record.slice(0, nl) : record).split("\t");
            const body = nl >= 0 ? record.slice(nl + 1) : "";
            if (head[0] === "S" && head.length >= 3) {
                schemeList.push({ id: head[1], name: spaced(head[1]), path: head[2], preview: KConfig.preview(body) });
            } else if (head[0] === "I" && head[1] !== "hicolor" && head[1] !== "default" && !seenIcons[head[1]]) {
                seenIcons[head[1]] = true;
                icons.push({ id: head[1], name: head[2] || head[1] });
            } else if (head[0] === "C" && !seenCursors[head[1]]) {
                seenCursors[head[1]] = true;
                cursors.push({ id: head[1], name: head[2] || head[1] });
            } else if (head[0] === "M" && head[1]) {
                mono.push(head[1].trim());
            }
        }
        const byName = (a, b) => a.name.localeCompare(b.name);
        schemes = schemeList.sort(byName);
        for (const i of icons) if (i.name === "Conflux") i.name = "Conflux (your own copy)";
        iconThemes = [{ id: IconTheme.conflux, name: "Conflux" }].concat(icons.sort(byName));
        cursorThemes = cursors.sort(byName);
        monoFonts = mono.filter(f => f !== "").sort((a, b) => a.localeCompare(b));
        loaded = true;
    }

    Process {
        id: cursorReader
        command: ["sh", "-c",
            'kreadconfig6 --file kcminputrc --group Mouse --key cursorTheme; ' +
            'kreadconfig6 --file kcminputrc --group Mouse --key cursorSize']
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                root.cursorTheme = (lines[0] || "").trim() || "breeze_cursors";
                root.cursorSize = parseInt(lines[1]) || 24;
            }
        }
    }

    // ---- Changing them

    // Commands run one after another: [{ command, then }]
    property var jobs: []

    function run(command, then) {
        jobs = jobs.concat([{ command: command, then: then || null }]);
        next();
    }

    function next() {
        if (job.running || jobs.length === 0) return;
        const j = jobs[0];
        jobs = jobs.slice(1);
        job.then = j.then;
        job.command = j.command;
        job.running = true;
    }

    // (done once it has ended and all it wrote is read)
    Process {
        id: job
        property var then: null
        property int code: 0
        property bool ended: false
        property bool read: false

        onStarted: {
            ended = false;
            read = false;
        }
        stdout: StdioCollector {
            id: jobOut
            onStreamFinished: {
                job.read = true;
                job.finish();
            }
        }
        stderr: StdioCollector { id: jobErrors }
        onExited: c => {
            code = c;
            ended = true;
            finish();
        }

        function finish() {
            if (!ended || !read) return;
            ended = false;
            const then = job.then;
            const code = job.code;
            const out = jobOut.text;
            const errors = jobErrors.text.trim();
            job.then = null;
            Qt.callLater(() => {
                if (code !== 0 && errors !== "") root.failed(errors);
                if (then) then(code, out);
                root.next();
            });
        }
    }

    // Tell apps, after kdeglobals changed, as System Settings does: KDE apps
    // ($1: 0 colors, 4 icons, 5 pointer, or "fonts"), and Hyprland when $2
    // is "reload"
    readonly property string notifyScript:
        'if [ "$1" = fonts ]; then dbus-send --session --type=signal /KDEPlatformTheme org.kde.KDEPlatformTheme.refreshFonts 2>/dev/null; ' +
        'else dbus-send --session --type=signal /KGlobalSettings org.kde.KGlobalSettings.notifyChange "int32:$1" int32:0 2>/dev/null; fi; ' +
        'if [ "$2" = reload ]; then hyprctl reload >/dev/null 2>&1; fi; true'

    // c: "r,g,b" or "#rrggbb", or "" for the color scheme's own
    function setAccent(c) {
        const parsed = c ? KConfig.color(c) : null;
        applyColors(scheme, parsed ? KConfig.colorText(parsed) : "");
    }

    // The color scheme with this id, with an accent color ("r,g,b", or "" for
    // the scheme's own)
    function applyColors(id, accentText) {
        const s = schemes.find(x => x.id === id);
        if (!s) {
            failed("The color scheme “" + id + "” was not found.");
            return;
        }
        // kdeglobals, the scheme and its SHA-1
        run(["sh", "-c", 'cat "${XDG_CONFIG_HOME:-$HOME/.config}/kdeglobals" 2>/dev/null; printf "\\036"; ' +
                         'cat "$1" && printf "\\036" && sha1sum < "$1"', "sh", s.path],
            (code, out) => {
                const parts = out.split("\x1e");
                if (code !== 0 || parts.length < 3) {
                    failed("Could not read the color scheme " + s.path + ".");
                    return;
                }
                const text = KConfig.applyScheme(parts[0], parts[1], id, accentText, parts[2].split(" ")[0].trim(), false);
                // written next to it, then put in its place; the name and
                // accent color last, so that apps are told
                run(["sh", "-c",
                     'f="${XDG_CONFIG_HOME:-$HOME/.config}/kdeglobals"; f=$(readlink -f "$f") || exit 1; ' +
                     'printf "%s" "$1" > "$f.kirkshell" || exit 1; chmod --reference="$f" "$f.kirkshell" 2>/dev/null; ' +
                     'mv -f "$f.kirkshell" "$f" || exit 1; ' +
                     'kwriteconfig6 --file kdeglobals --group General --key ColorScheme --notify "$2"; ' +
                     'if [ -n "$3" ]; then kwriteconfig6 --file kdeglobals --group General --key AccentColor --notify "$3"; ' +
                     'else kwriteconfig6 --file kdeglobals --group General --key AccentColor --notify --delete; fi; ' +
                     'set -- 0 reload; ' + notifyScript,
                     "sh", text, id, accentText], () => redraw.restart());
            });
    }

    // Fonts: "family,size,..." as KDE keeps them, with a new family and size
    function fontText(old, family, size) {
        const parts = String(old || "").split(",");
        if (parts.length < 2) return family + "," + size + ",-1,5,400,0,0,0,0,0,0,0,0,0,0,1";
        parts[0] = family;
        parts[1] = String(size);
        return parts.join(",");
    }

    function fontFamily(f) {
        return String(f).split(",")[0] || "";
    }

    function fontSize(f) {
        return parseFloat(String(f).split(",")[1]) || 10;
    }

    // The font of menus, toolbars, window titles and the rest, as System
    // Settings' "Adjust All Fonts" does
    function setFont(family, size) {
        const small = Math.max(6, size - 2);
        run(["sh", "-c",
             'w() { kwriteconfig6 --file kdeglobals --group "$1" --key "$2" --notify -- "$3"; }; ' +
             'w General font "$1"; w General menuFont "$2"; w General toolBarFont "$3"; w WM activeFont "$4"; ' +
             'w General smallestReadableFont "$5"; set -- fonts reload; ' + notifyScript, "sh",
             fontText(font, family, size),
             fontText(Theme.value("General", "menuFont", font), family, size),
             fontText(Theme.value("General", "toolBarFont", font), family, size),
             fontText(Theme.value("WM", "activeFont", font), family, size),
             fontText(Theme.value("General", "smallestReadableFont", font), family, small)]);
    }

    function setFixedFont(family, size) {
        run(["sh", "-c", 'kwriteconfig6 --file kdeglobals --group General --key fixed --notify -- "$1"; set -- fonts; ' + notifyScript,
             "sh", fontText(fixedFont, family, size)]);
    }

    // Tells apps to load the icon theme: once for each kind of icon, as
    // System Settings does (the first can still find the old name)
    readonly property string iconScript: 'set -- 4; ' + notifyScript + '; for g in 0 1 2 3 4 5; do ' +
        'dbus-send --session --type=signal /KIconLoader org.kde.KIconLoader.iconChanged "int32:$g" 2>/dev/null; done; true'

    // (with qt6ct, AppLook tells apps, as they take the name from there)
    function setIconTheme(id) {
        if (id === IconTheme.conflux) {
            IconTheme.use();
            return;
        }
        run(["sh", "-c", 'kwriteconfig6 --file kdeglobals --group Icons --key Theme --notify -- "$1"' +
             (AppLook.qt6ct ? "" : "; " + iconScript), "sh", id], () => redraw.restart());
    }

    // The shell's own icons, drawn again with the new icon theme or colors
    // once it has them
    Timer {
        id: redraw
        interval: 400
        // (with qt6ct, AppLook knows when)
        onTriggered: if (!AppLook.qt6ct) Theme.redrawIcons()
    }

    // The mouse pointer: Hyprland's at once; apps started from now on
    // (some only after logging in again)
    function setCursor(theme, size) {
        cursorTheme = theme;
        cursorSize = size;
        run(["sh", "-c",
             'kwriteconfig6 --file kcminputrc --group Mouse --key cursorTheme --notify -- "$1"; ' +
             'kwriteconfig6 --file kcminputrc --group Mouse --key cursorSize --notify -- "$2"; ' +
             'hyprctl setcursor "$1" "$2" >/dev/null 2>&1; ' +
             'systemctl --user set-environment "XCURSOR_THEME=$1" "XCURSOR_SIZE=$2" 2>/dev/null; ' +
             'XCURSOR_THEME=$1 XCURSOR_SIZE=$2 dbus-update-activation-environment XCURSOR_THEME XCURSOR_SIZE 2>/dev/null; ' +
             'set -- 5; ' + notifyScript, "sh", theme, String(size)]);
    }
}
