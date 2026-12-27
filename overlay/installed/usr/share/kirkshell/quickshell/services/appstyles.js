.pragma library
.import "kconfig.js" as KConfig
.import "../common/contrast.js" as Contrast

// Kirkshell's look for apps that don't get all of it from KDE's settings: GTK
// and GNOME-style (libadwaita) apps, and the code in Kate's editor.
// AppStyles.qml puts what this makes where the apps look for it.

// The colors of light or dark mode, from kdeglobals with that mode's color
// scheme in it. The page, cards and accent color are worked out as Theme.qml
// does for the shell.
function colors(globalsText) {
    const g = KConfig.read(globalsText);
    const set = name => KConfig.colorSet(g, name, "active");
    const qml = c => Qt.rgba(c.r / 255, c.g / 255, c.b / 255, 1);
    const win = set("Colors:Window"), selection = set("Colors:Selection");
    const window = qml(win.BackgroundNormal), text = qml(win.ForegroundNormal);
    const onAccent = qml(selection.ForegroundNormal);
    const dark = 0.299 * window.r + 0.587 * window.g + 0.114 * window.b < 0.5;
    const picked = KConfig.color(KConfig.entry(g.General, "AccentColor"));
    const accent = qml(picked || selection.BackgroundNormal);
    const raised = (shade, light) => dark ? Contrast.mix(window, text, shade) : Contrast.mix(window, Contrast.white, light);
    const card = raised(0.062, 0.88);
    // (words are hardest to read in a lit row on a card)
    const words = c => Contrast.words(c, text, Contrast.mix(card, text, 0.1));
    return {
        dark: dark,
        window: window,
        view: qml(set("Colors:View").BackgroundNormal),
        text: text,
        muted: words(qml(win.ForegroundInactive)),
        page: raised(0.025, 0.45),
        card: card,
        accent: accent,
        onAccent: onAccent,
        accentFill: Contrast.fill(accent, onAccent),
        accentWords: words(accent),
        selection: qml(selection.BackgroundNormal),
    };
}

function hex(c) {
    const h = v => ("0" + Math.round(v * 255).toString(16)).slice(-2);
    return "#" + h(c.r) + h(c.g) + h(c.b);
}

// Not rounded to whole numbers: apps make shades of a card's color, where a
// cream rounded that close to white would turn pink
function exact(c) {
    return "rgb(" + [c.r, c.g, c.b].map(v => (v * 255).toFixed(1)).join(", ") + ")";
}

// ---------------------------------------------------------------- GTK and GNOME-style apps

// ~/.config/gtk-3.0/kirkshell.css: only the styles in share/gtk/gtk-3.css
// (KDE's helper gives GTK 3 apps the colors)
//  folder: share/gtk
function gtk3(folder) {
    return head(folder + "/gtk-3.css");
}

// ~/.config/gtk-4.0/kirkshell.css: libadwaita's colors by the names it gives
// them, for both modes, so an open app follows a switch between them. And the
// styles in share/gtk/gtk-4.css.
//  modes: the colors of light and dark mode (or of one of them)
function gtk4(modes, folder) {
    return head(folder + "/gtk-4.css") + modes.map(c => "\n" + mode(c)).join("");
}

function head(styles) {
    return "/* Written by Kirkshell (Kirkshell Settings > Appearance).\n" +
           " * Styles of your own go in gtk.css, next to this. */\n" +
           '@import url("file://' + styles.split("/").map(encodeURIComponent).join("/") + '");\n';
}

function mode(c) {
    const text = hex(c.text), window = hex(c.window), card = exact(c.card);
    const named = {
        accent_bg_color: hex(c.accentFill),
        accent_fg_color: hex(c.onAccent),
        accent_color: hex(c.accentWords),
        window_bg_color: window,
        view_bg_color: hex(c.view),
        headerbar_bg_color: window,
        headerbar_backdrop_color: window,
        headerbar_border_color: text,
        sidebar_bg_color: window,
        sidebar_backdrop_color: window,
        secondary_sidebar_bg_color: hex(c.page),
        secondary_sidebar_backdrop_color: hex(c.page),
        // (see-through in dark mode: cards are on pages and dialogs)
        card_bg_color: c.dark ? "alpha(" + text + ", 0.062)" : card,
        dialog_bg_color: hex(c.page),
        popover_bg_color: card,
        thumbnail_bg_color: card,
    };
    for (const of of ["window", "view", "headerbar", "sidebar", "secondary_sidebar", "card", "dialog", "popover", "thumbnail"])
        named[of + "_fg_color"] = text;
    const own = {
        "--accent-color": hex(c.accentWords),
        "--active-toggle-bg-color": c.dark ? "alpha(" + text + ", 0.16)" : card,
        "--active-toggle-fg-color": text,
        "--overview-bg-color": hex(Contrast.mix(c.window, c.view, 0.5)),
        "--overview-fg-color": text,
        // the close button's, as on Kirkshell's title bars
        "--kirkshell-accent": hex(c.accent),
        "--kirkshell-on-accent": hex(c.onAccent),
    };
    let css = "@media (prefers-color-scheme: " + (c.dark ? "dark" : "light") + ") {\n";
    for (const k in named) css += "  @define-color " + k + " " + named[k] + ";\n";
    css += "  :root {\n";
    for (const k in own) css += "    " + k + ": " + own[k] + ";\n";
    return css + "  }\n}\n";
}

// ---------------------------------------------------------------- Kate

// The colors of the Kirkus terminal, for code
const CODE = { red: "#f08076", green: "#8abe78", orange: "#f2a93b", blue: "#8cb4e6", purple: "#d89cd8", teal: "#60b8b0" };

// A theme for KDE's code editors (Kate, KWrite; KSyntaxHighlighting's
// format). They pick the theme whose background is the color scheme's, and
// among those the one with its selection color, unless another was chosen in
// their settings.
function editorTheme(c) {
    const line = Contrast.mix(c.view, c.text, 0.045);
    const readable = x => Contrast.words(x, c.text, line);
    // the terminal's colors are made for a dark background: deeper on a light one
    const code = {};
    for (const k in CODE) code[k] = Contrast.fill(Qt.color(CODE[k]), line);
    // behind words: as much of a color as they allow
    const behind = (x, amount) => {
        let m = c.view;
        for (let t = amount; t > 0; t -= 0.02) {
            m = Contrast.mix(c.view, x, t);
            if (Contrast.contrast(m, c.text) >= Contrast.needed) break;
        }
        return m;
    };
    const shade = t => hex(Contrast.mix(c.view, c.text, t));
    const quiet = readable(Contrast.mix(c.view, c.muted, 0.7));

    const styles = {
        Normal: [c.text], Others: [c.text],
        Keyword: [code.purple, "bold"], ControlFlow: [code.purple, "bold"],
        Import: [code.purple], Preprocessor: [code.purple],
        Function: [code.blue], Attribute: [code.blue], Extension: [code.blue],
        DataType: [code.teal], BuiltIn: [code.teal], SpecialChar: [code.teal],
        Variable: [code.red],
        DecVal: [code.orange], BaseN: [code.orange], Float: [code.orange], Constant: [code.orange],
        String: [code.green], Char: [code.green], VerbatimString: [code.green], SpecialString: [code.green],
        Operator: [readable(Contrast.mix(c.text, c.muted, 0.6))],
        Comment: [readable(c.muted)],
        Documentation: [readable(Contrast.mix(c.muted, code.green, 0.4))],
        Annotation: [readable(Contrast.mix(c.muted, code.blue, 0.6))],
        CommentVar: [readable(Contrast.mix(c.muted, code.teal, 0.6))],
        Information: [code.orange], Warning: [code.red], Error: [code.red, "underline"],
    };
    const text = {};
    for (const k in styles) {
        text[k] = { "text-color": hex(styles[k][0]), "selected-text-color": hex(c.onAccent) };
        if (styles[k][1]) text[k][styles[k][1]] = true;
    }
    const lit = (x, amount) => {
        const back = behind(x, amount);
        return { "text-color": hex(Contrast.words(x, c.text, back)), "selected-text-color": hex(c.onAccent), "background-color": hex(back) };
    };
    text.RegionMarker = lit(code.blue, 0.14);
    text.Alert = lit(code.orange, 0.18);
    text.Alert.bold = true;

    return JSON.stringify({
        metadata: {
            name: c.dark ? "Kirkshell Dark" : "Kirkshell Light",
            revision: 1,
            copyright: ["Written by Kirkshell from your colors (Kirkshell Settings > Appearance)"],
            license: "",
        },
        "text-styles": text,
        "editor-colors": {
            BackgroundColor: hex(c.view),
            TextSelection: hex(c.selection),
            CurrentLine: hex(line),
            IconBorder: hex(c.view),
            Separator: hex(c.view),
            LineNumbers: hex(quiet),
            CurrentLineNumber: hex(readable(c.accentWords)),
            CodeFolding: hex(behind(c.accent, 0.3)),
            BracketMatching: hex(behind(c.accent, 0.45)),
            SearchHighlight: hex(behind(code.orange, 0.4)),
            ReplaceHighlight: hex(behind(code.green, 0.4)),
            IndentationLine: shade(0.12),
            WordWrapMarker: shade(0.08),
            TabMarker: shade(0.25),
            SpellChecking: hex(code.red),
            ModifiedLines: hex(code.orange),
            SavedLines: hex(code.green),
            MarkBookmark: hex(c.accent),
            MarkBreakpointActive: hex(code.red),
            MarkBreakpointReached: hex(code.orange),
            MarkBreakpointDisabled: shade(0.4),
            MarkExecution: shade(0.3),
            MarkWarning: hex(code.orange),
            MarkError: hex(code.red),
            TemplateBackground: shade(0.06),
            TemplatePlaceholder: hex(behind(code.green, 0.25)),
            TemplateFocusedPlaceholder: hex(behind(code.green, 0.4)),
            TemplateReadOnlyPlaceholder: hex(behind(code.red, 0.25)),
        },
    }, null, 4) + "\n";
}
