.pragma library

// Words that are easy to read: a contrast of at least 4.5 to 1 with what is
// behind them (WCAG's rule for text). Theme.qml works its colors out with
// this. Colors are QML's (r, g, b and a from 0 to 1).

// (4.5, and a bit for rounding)
const needed = 4.55;

const black = Qt.rgba(0, 0, 0, 1);
const white = Qt.rgba(1, 1, 1, 1);

// How well two colors can be told apart (WCAG: 1 to 21)
function contrast(a, b) {
    const light = c => {
        const f = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
    };
    const x = light(a), y = light(b);
    return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05);
}

function mix(a, b, t) {
    return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t);
}

// Where gray and colored words are hardest to read: in a row lit up, on a
// pop-up (`surface`, this much of it: `alpha`) with a white window behind it,
// or a black one in light mode. In dark mode Hyprland's blur shows what is
// behind half as bright (hypr/kirkshell/look.lua).
function hardest(surface, alpha, text, dark) {
    const behind = dark ? mix(black, white, 0.5) : black;
    return mix(mix(behind, surface, alpha), text, 0.1);
}

// `c` for words on `background`: moved toward the text color, only as far as
// it takes
function words(c, text, background) {
    for (let t = 0; t < 1; t += 0.02) {
        const m = mix(c, text, t);
        if (contrast(m, background) >= needed) return m;
    }
    return text;
}

// Where a color goes to stand out more behind words in `ink`: deeper behind
// light words, lighter behind dark ones
function away(ink) {
    return contrast(ink, black) > contrast(ink, white) ? black : white;
}

// `c` behind words in `ink`: the same color, only as much deeper (or
// lighter) as it takes
function fill(c, ink) {
    const step = away(ink) === black ? -0.01 : 0.01;
    let f = c;
    for (let l = c.hslLightness; l > 0 && l < 1 && contrast(f, ink) < needed; l += step)
        f = Qt.hsla(Math.max(0, c.hslHue), c.hslSaturation, l, 1);
    return f;
}
