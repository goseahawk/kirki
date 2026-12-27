.pragma library

// For the lock screen and the login screen (SignIn.qml; the login screen has
// a copy of this file) and the Kirkus bird.

// The time for a big clock: without seconds, AM and PM. (They are taken out
// once it is written: a format without them counts to 24.)
function bigClock(date, format) {
    const marked = format.replace(/[:.]ss?/, "")
        .replace(/'[^']*'|ap?/gi, part => part[0] === "'" ? part : "'\u0001'" + part + "'\u0001'");
    return Qt.formatTime(date, marked).replace(/\u0001.*\u0001/, "").trim();
}

// A date's format ("dddd, MMMM d"), with the day before the month where that
// is usual: `short` is the language's own short date
function dateFormat(format, short) {
    return /^[^d]*M/.test(short) ? format : format.replace(/(M+) d/, "d $1");
}

// The Kirkus bird (the theme's kirkus-mark.svg) in colors of its own, for an
// Image. A style in it says its body is in the color of text, as in KDE's
// icons; its head is the path with a color of its own.
function bird(drawing, body, head) {
    return "data:image/svg+xml," + encodeURIComponent(
        drawing.replace(/(\.ColorScheme-Text\s*\{\s*color:\s*)[^;}]+/, "$1" + body)
               .replace(/(<path\b[^>]*\sfill=["'])[^"']+/g, "$1" + head));
}
