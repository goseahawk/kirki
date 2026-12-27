import QtQuick
import "../quickshell/common/contrast.js" as Contrast
import "../quickshell/services/kconfig.js" as KConfig
import "../quickshell/services/appstyles.js" as Styles

// Checks the colors Kirkshell writes for GNOME-style apps and for Kate's
// editor (quickshell/services/appstyles.js), in light and dark mode with each
// accent color, and what it does about Konsole's settings. From the
// repository folder:
//   QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qml tests/appstyles-test.qml
QtObject {
    id: test

    property int checks: 0
    property int failures: 0

    // The Kirkus colors
    readonly property var looks: [
        { name: "light", window: "243,239,230", text: "22,23,27", muted: "95,91,82", view: "250,248,243" },
        { name: "dark", window: "31,32,37", text: "243,239,230", muted: "162,158,149", view: "22,23,27" }
    ]

    // The ones to pick from in Kirkshell Settings > Appearance
    readonly property var accents: ["#9b6ef3", "#3d8fe9", "#12a594", "#46a758", "#f2a93b", "#e9643a", "#e5484d", "#e93a9a", "#8b8d98"]

    // Every kind of text there is in KDE's editor (KSyntaxHighlighting)
    readonly property var kinds: ["Normal", "Keyword", "Function", "Variable", "ControlFlow", "Operator", "BuiltIn", "Extension",
        "Preprocessor", "Attribute", "Char", "SpecialChar", "String", "VerbatimString", "SpecialString", "Import", "DataType",
        "DecVal", "BaseN", "Float", "Constant", "Comment", "Documentation", "Annotation", "CommentVar", "RegionMarker",
        "Information", "Warning", "Alert", "Others", "Error"]

    function check(ok, what) {
        checks++;
        if (!ok) {
            failures++;
            console.warn("FAIL: " + what);
        }
    }

    function same(what, expected, actual) {
        check(expected === actual, what + "\n  expected: " + expected + "\n  got:      " + actual);
    }

    // At least 4.5 to 1
    function readable(what, words, behind) {
        const c = Contrast.contrast(Qt.color(words), Qt.color(behind));
        check(c >= 4.5, what + ": " + words + " on " + behind + ": " + c.toFixed(2));
    }

    // The colors Kirkshell works out from kdeglobals, as Kirkshell Settings
    // writes it
    function colors(look, accent) {
        const scheme = "[Colors:Window]\nBackgroundNormal=" + look.window + "\nForegroundNormal=" + look.text +
                       "\nForegroundInactive=" + look.muted + "\n\n[Colors:View]\nBackgroundNormal=" + look.view +
                       "\nForegroundNormal=" + look.text + "\n\n[Colors:Selection]\nBackgroundNormal=242,169,59\nForegroundNormal=22,23,27\n";
        const a = Qt.color(accent);
        const kde = [a.r, a.g, a.b].map(v => Math.round(v * 255)).join(",");
        return Styles.colors(KConfig.applyScheme("", scheme, "Pretend", kde, "abc123", true));
    }

    // { name: "#rrggbb" } of the part for light or dark mode
    function named(css, name) {
        const part = css.split("@media (prefers-color-scheme: ").filter(p => p.startsWith(name + ")"))[0] || "";
        const out = {};
        for (const line of part.split("\n")) {
            const m = line.match(/^ *@define-color (\w+) (.*);$/);
            if (!m) continue;
            const rgb = m[2].match(/^rgb\((.*), (.*), (.*)\)$/);
            out[m[1]] = rgb ? Styles.hex(Qt.rgba(rgb[1] / 255, rgb[2] / 255, rgb[3] / 255, 1)) : m[2];
        }
        return out;
    }

    function gnome(look, c, css) {
        const n = named(css, look.name);
        const what = look.name + ", " + Styles.hex(c.accent) + ": GNOME-style apps: ";
        // (cards are see-through in dark mode)
        const card = look.name === "dark" ? Styles.hex(c.card) : n.card_bg_color;
        readable(what + "words on the accent color", n.accent_fg_color, n.accent_bg_color);
        for (const on of [["windows", n.window_bg_color], ["lists", n.view_bg_color], ["cards", card], ["dialogs", n.dialog_bg_color], ["menus", n.popover_bg_color]]) {
            readable(what + "words in the accent color on " + on[0], n.accent_color, on[1]);
            readable(what + "words on " + on[0], n.window_fg_color, on[1]);
        }
        for (const k in n) if (/_bg_color$/.test(k) && k !== "accent_bg_color")
            check(n[k.replace("_bg_", "_fg_")] === n.window_fg_color, what + k + " comes with the words on it");
    }

    function kate(look, c) {
        const what = look.name + ", " + Styles.hex(c.accent) + ": Kate: ";
        const theme = JSON.parse(Styles.editorTheme(c));
        const text = theme["text-styles"], editor = theme["editor-colors"];
        same(what + "its name", look.name === "dark" ? "Kirkshell Dark" : "Kirkshell Light", theme.metadata.name);
        // Kate picks the theme by these two
        same(what + "the color scheme's background", Styles.hex(c.view), editor.BackgroundColor);
        same(what + "the color scheme's selection", Styles.hex(c.selection), editor.TextSelection);
        for (const k of kinds) {
            if (!text[k]) {
                check(false, what + "no color for " + k);
                continue;
            }
            for (const on of ["BackgroundColor", "CurrentLine"])
                readable(what + k + " on " + on, text[k]["text-color"], text[k]["background-color"] || editor[on]);
            readable(what + k + ", selected", text[k]["selected-text-color"], editor.TextSelection);
        }
        for (const k of ["LineNumbers", "CurrentLineNumber"]) readable(what + k, editor[k], editor.CurrentLine);
        for (const k of ["SearchHighlight", "ReplaceHighlight", "BracketMatching", "CodeFolding", "TemplatePlaceholder", "TemplateFocusedPlaceholder", "TemplateReadOnlyPlaceholder"])
            readable(what + "words on " + k, text.Normal["text-color"], editor[k]);
    }

    Component.onCompleted: {
        for (const accent of accents) {
            const modes = looks.map(look => colors(look, accent));
            const css = Styles.gtk4(modes, "/usr/share");
            looks.forEach((look, i) => {
                const c = modes[i];
                same(look.name + ": which mode it is", look.name === "dark", c.dark);
                same(look.name + ": the accent color", accent, Styles.hex(c.accent));
                gnome(look, c, css);
                kate(look, c);
            });
        }

        const modes = looks.map(look => colors(look, "#9b6ef3"));
        const parts = css => (css.match(/@media/g) || []).length;
        same("GNOME-style apps: light and dark in one file", 2, parts(Styles.gtk4(modes, "/usr/share")));
        same("GNOME-style apps: with colors for one mode only", 1, parts(Styles.gtk4([modes[1]], "/usr/share")));
        check(!/undefined|NaN/.test(Styles.gtk4(modes, "/usr/share") + modes.map(Styles.editorTheme).join("")), "every color is there");
        for (const [version, css] of [["3", Styles.gtk3("/home/a b/ü%/gtk")], ["4", Styles.gtk4(modes, "/home/a b/ü%/gtk")]])
            check(css.includes('@import url("file:///home/a%20b/%C3%BC%25/gtk/gtk-' + version + '.css");\n'), "GTK " + version + ": a folder with a space in its name");

        // Konsole's settings
        same("Konsole: before its first start", "done", KConfig.konsoleFix(""));
        same("Konsole: with a profile set by the theme", "done", KConfig.konsoleFix("[Desktop Entry]\nDefaultProfile=kirkus.profile\n"));
        same("Konsole: after it left a color scheme without a name", "clear", KConfig.konsoleFix("[General]\nConfigVersion=1\n\n[UiSettings]\nColorScheme=\n"));
        same("Konsole: all is well", "", KConfig.konsoleFix("[General]\nConfigVersion=1\n"));
        same("Konsole: a color scheme that was picked", "", KConfig.konsoleFix("[General]\nConfigVersion=1\n\n[UiSettings]\nColorScheme=BreezeDark\n"));
        same("Konsole: settings from an older version are left to it", "", KConfig.konsoleFix("[UiSettings]\nWindowColorScheme=BreezeDark\n"));

        console.warn(checks + " checks, " + failures + " failed");
        Qt.exit(failures === 0 ? 0 : 1);
    }
}
