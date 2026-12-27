.pragma library

// KDE config files (kdeglobals and color schemes) and color schemes,
// worked out the way Plasma does it (plasma-workspace's colorsapplicator,
// KDE's KColorUtils), so KDE apps and Plasma see the same colors.

// ---------------------------------------------------------------- files

// A config file as blocks of lines, one per [Group] (the first one, with
// no name, holds anything before the first group): [{ name, lines }].
// Groups inside groups are named as in the file: "Colors:Header][Inactive".
function parse(text) {
    const blocks = [{ name: null, lines: [] }];
    for (const line of String(text || "").split("\n")) {
        const g = line.match(/^\s*\[(.*)\]\s*$/);
        if (g) blocks.push({ name: g[1], lines: [] });
        else blocks[blocks.length - 1].lines.push(line);
    }
    return blocks;
}

// For bash scripts that read several files: "show FILE" prints one, without
// starting a program for each ("cat"), and "dirs" is where shared files are,
// yours first. $c and $d are the folders for settings and for your own data.
var READ = 'c=${XDG_CONFIG_HOME:-$HOME/.config} d=${XDG_DATA_HOME:-$HOME/.local/share}; ' +
    'IFS=: read -ra dirs <<<"$d:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"; ' +
    'show() { local text=; [ -r "$1" ] && IFS= read -rd "" text <"$1"; printf "%s" "$text"; }; ';

function keyOf(line) {
    if (/^\s*[#;]/.test(line)) return null;
    const eq = line.indexOf("=");
    if (eq <= 0) return null;
    return line.slice(0, eq).trim().replace(/\[\$[a-z]+\]$/, "");
}

// { group: { key: value } } (the last value wins)
function read(text) {
    const out = {};
    for (const b of parse(text)) {
        if (b.name === null) continue;
        const g = out[b.name] || (out[b.name] = {});
        for (const line of b.lines) {
            const k = keyOf(line);
            if (k !== null) g[k] = line.slice(line.indexOf("=") + 1).trim();
        }
    }
    return out;
}

function stringify(blocks) {
    const parts = [];
    for (const b of blocks) {
        // no blank lines at the ends of a group; one between groups
        const lines = b.lines.slice();
        while (lines.length > 0 && lines[lines.length - 1].trim() === "") lines.pop();
        if (b.name === null) {
            while (lines.length > 0 && lines[0].trim() === "") lines.shift();
            if (lines.length > 0) parts.push(lines.join("\n"));
        } else if (lines.length > 0) {
            parts.push("[" + b.name + "]\n" + lines.join("\n"));
        }
    }
    return parts.join("\n\n") + "\n";
}

function blockOf(blocks, group, create) {
    for (const b of blocks)
        if (b.name === group) return b;
    if (!create) return null;
    const b = { name: group, lines: [] };
    blocks.push(b);
    return b;
}

// Set (or, with null, remove) keys of a group: { key: value }
function setKeys(blocks, group, entries) {
    const b = blockOf(blocks, group, true);
    const left = Object.assign({}, entries);
    const lines = [];
    for (const line of b.lines) {
        const k = keyOf(line);
        if (k === null || !(k in entries)) {
            lines.push(line);
        } else if (k in left) {
            if (left[k] !== null) lines.push(k + "=" + left[k]);
            delete left[k];
        }
    }
    // new keys go after the last line of the group, not after blank lines
    let end = lines.length;
    while (end > 0 && lines[end - 1].trim() === "") end--;
    const added = [];
    for (const k in left)
        if (left[k] !== null) added.push(k + "=" + left[k]);
    b.lines = lines.slice(0, end).concat(added, lines.slice(end));
}

// Remove a group and the groups inside it
function deleteGroup(blocks, group) {
    for (const b of blocks)
        if (b.name === group || (b.name !== null && b.name.startsWith(group + "]["))) b.lines = [];
}

// ---------------------------------------------------------------- colors

// "r,g,b", "r,g,b,a" or "#rrggbb" to { r, g, b, a } (0-255), or null
function color(text) {
    if (text === undefined || text === null) return null;
    const s = String(text).trim();
    let m = s.match(/^(\d+)\s*,\s*(\d+)\s*,\s*(\d+)(?:\s*,\s*(\d+))?$/);
    if (m) return { r: clamp255(+m[1]), g: clamp255(+m[2]), b: clamp255(+m[3]), a: m[4] === undefined ? 255 : clamp255(+m[4]) };
    m = s.match(/^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i);
    if (m) return { r: parseInt(m[1], 16), g: parseInt(m[2], 16), b: parseInt(m[3], 16), a: 255 };
    return null;
}

function clamp255(v) {
    return Math.max(0, Math.min(255, v));
}

// As KDE writes them: "r,g,b" ("r,g,b,a" when see-through)
function colorText(c) {
    return c.a === 255 ? c.r + "," + c.g + "," + c.b : c.r + "," + c.g + "," + c.b + "," + c.a;
}

function hex(c) {
    const h = v => ("0" + v.toString(16)).slice(-2);
    return "#" + h(c.r) + h(c.g) + h(c.b);
}

function fromF(r, g, b) {
    const ch = v => Math.round(Math.max(0, Math.min(1, v)) * 255);
    return { r: ch(r), g: ch(g), b: ch(b), a: 255 };
}

const BLACK = { r: 0, g: 0, b: 0, a: 255 };
const WHITE = { r: 255, g: 255, b: 255, a: 255 };

// KDE's HCY color space (KColorSpaces::KHCY, Rec. 709)
const YC = [0.2126, 0.7152, 0.0722];
const norm = a => a < 1 ? (a > 0 ? a : 0) : 1;
const gamma = n => Math.pow(norm(n), 2.2);
const igamma = n => Math.pow(norm(n), 1 / 2.2);

function wrap(a) {
    const r = a % 1;
    return r < 0 ? 1 + r : (r > 0 ? r : 0);
}

function toHCY(c) {
    const r = gamma(c.r / 255), g = gamma(c.g / 255), b = gamma(c.b / 255);
    const y = r * YC[0] + g * YC[1] + b * YC[2];
    const p = Math.max(r, g, b), n = Math.min(r, g, b), d = 6 * (p - n);
    let h;
    if (n === p) h = 0;
    else if (r === p) h = (g - b) / d;
    else if (g === p) h = (b - r) / d + 1 / 3;
    else h = (r - g) / d + 2 / 3;
    const ch = (r === g && g === b) ? 0 : Math.max((y - n) / y, (p - y) / (1 - y));
    return { h: h, c: ch, y: y };
}

function fromHCY(k) {
    const h = wrap(k.h), c = norm(k.c), y = norm(k.y);
    const hs = h * 6;
    let th, tm;
    if (hs < 1) { th = hs; tm = YC[0] + YC[1] * th; }
    else if (hs < 2) { th = 2 - hs; tm = YC[1] + YC[0] * th; }
    else if (hs < 3) { th = hs - 2; tm = YC[1] + YC[2] * th; }
    else if (hs < 4) { th = 4 - hs; tm = YC[2] + YC[1] * th; }
    else if (hs < 5) { th = hs - 4; tm = YC[2] + YC[0] * th; }
    else { th = 6 - hs; tm = YC[0] + YC[2] * th; }
    let tn, to, tp;
    if (tm >= y) {
        tp = y + y * c * (1 - tm) / tm;
        to = y + y * c * (th - tm) / tm;
        tn = y - (y * c);
    } else {
        tp = y + (1 - y) * c;
        to = y + (1 - y) * c * (th - tm) / (1 - tm);
        tn = y - (1 - y) * c * tm / (1 - tm);
    }
    const [P, O, N] = [igamma(tp), igamma(to), igamma(tn)];
    if (hs < 1) return fromF(P, O, N);
    if (hs < 2) return fromF(O, P, N);
    if (hs < 3) return fromF(N, P, O);
    if (hs < 4) return fromF(N, O, P);
    if (hs < 5) return fromF(O, N, P);
    return fromF(P, N, O);
}

function luma(c) {
    return gamma(c.r / 255) * YC[0] + gamma(c.g / 255) * YC[1] + gamma(c.b / 255) * YC[2];
}

function contrastRatio(c1, c2) {
    const y1 = luma(c1), y2 = luma(c2);
    return y1 > y2 ? (y1 + 0.05) / (y2 + 0.05) : (y2 + 0.05) / (y1 + 0.05);
}

function lighten(c, ky, kc) {
    ky = ky === undefined ? 0.5 : ky;
    kc = kc === undefined ? 1 : kc;
    const k = toHCY(c);
    k.y = 1 - norm((1 - k.y) * (1 - ky));
    k.c = 1 - norm((1 - k.c) * kc);
    return fromHCY(k);
}

function darken(c, ky, kc) {
    ky = ky === undefined ? 0.5 : ky;
    kc = kc === undefined ? 1 : kc;
    const k = toHCY(c);
    k.y = norm(k.y * (1 - ky));
    k.c = norm(k.c * kc);
    return fromHCY(k);
}

// One color over another (Qt keeps whole numbers: the fractions are cut off)
function alphaBlend(fg, fa, bg) {
    if (fa === 0) return bg;
    const mix = (f, b) => Math.floor(fa * f + (1 - fa) * b);
    return { r: mix(fg.r, bg.r), g: mix(fg.g, bg.g), b: mix(fg.b, bg.b), a: 255 };
}

function accentBackground(accent, background) {
    return alphaBlend(accent, 0.7, background || BLACK);
}

// Black or white text on the accent color, dimmed when not active
function accentForeground(accent, active) {
    const text = contrastRatio(accent, WHITE) < 4.5 ? BLACK : WHITE;
    return alphaBlend(text, active ? 1 : 0.6, accent);
}

// Tint a color with another, keeping its lightness (OKLab)
function toLinear(v) {
    v /= 255;
    return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
}

function fromLinear(v) {
    return v <= 0.0031308 ? v * 12.92 : 1.055 * Math.pow(v, 1 / 2.4) - 0.055;
}

function toOKLab(c) {
    const r = toLinear(c.r), g = toLinear(c.g), b = toLinear(c.b);
    const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    return {
        L: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
        a: 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
        b: 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    };
}

function fromOKLab(lab) {
    const l = Math.pow(lab.L + 0.3963377774 * lab.a + 0.2158037573 * lab.b, 3);
    const m = Math.pow(lab.L - 0.1055613458 * lab.a - 0.0638541728 * lab.b, 3);
    const s = Math.pow(lab.L - 0.0894841775 * lab.a - 1.2914855480 * lab.b, 3);
    const r = +4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s;
    const g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s;
    const b = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s;
    const ch = v => fromLinear(Math.max(0, Math.min(1, v)));
    return fromF(ch(r), ch(g), ch(b));
}

function tint(base, withColor, factor) {
    const lab = toOKLab(base || BLACK);
    const w = toOKLab(withColor || BLACK);
    lab.a = lab.a + (w.a - lab.a) * factor;
    lab.b = lab.b + (w.b - lab.b) * factor;
    return fromOKLab(lab);
}

// ---------------------------------------------------------------- schemes

const SETS = ["Colors:View", "Colors:Window", "Colors:Button", "Colors:Selection",
              "Colors:Tooltip", "Colors:Complementary", "Colors:Header"];
const ROLES = ["BackgroundNormal", "BackgroundAlternate", "ForegroundNormal", "ForegroundInactive",
               "ForegroundActive", "ForegroundLink", "ForegroundVisited", "ForegroundNegative",
               "ForegroundNeutral", "ForegroundPositive", "DecorationFocus", "DecorationHover"];
const ACCENT_ROLES = ["ForegroundActive", "ForegroundLink", "DecorationFocus", "DecorationHover"];
const EFFECTS = ["Enable", "ChangeSelectionColor", "IntensityEffect", "IntensityAmount", "ColorEffect",
                 "ColorAmount", "Color", "ContrastEffect", "ContrastAmount"];

function bool(text, fallback) {
    if (text === undefined) return fallback;
    const s = String(text).trim().toLowerCase();
    return s === "true" || s === "1" || s === "yes" || s === "on";
}

// kdeglobals with a color scheme put in, as System Settings does it.
//  name: the scheme's name (its file name without ".colors")
//  accent: "r,g,b" for an accent color, "" for the scheme's own, or
//          undefined to keep the accent kdeglobals has
//  hash: the scheme file's SHA-1, which Plasma keeps to see it change
//  writeGeneral: false leaves the scheme's name and the accent color out,
//           to be written afterwards so that apps are told (kwriteconfig6)
function applyScheme(globalsText, schemeText, name, accent, hash, writeGeneral) {
    const blocks = parse(globalsText);
    const globals = read(globalsText);
    const scheme = read(schemeText);
    const general = scheme["General"] || {};

    if (accent === undefined) accent = (globals["General"] || {})["AccentColor"] || "";
    const accentColor = accent ? color(accent) : null;
    const hasAccent = accentColor !== null && accentColor.a !== 0;
    const titlebarAccent = bool(general["TitlebarIsAccentColored"], bool(general["accentActiveTitlebar"], false));
    const tintAccent = general["TintFactor"] !== undefined;
    const tintFactor = tintAccent && !isNaN(parseFloat(general["TintFactor"])) ? parseFloat(general["TintFactor"]) : 0.15;
    const schemeColor = (group, key) => color((scheme[group] || {})[key]);
    const tinted = c => tint(c, accentColor, tintFactor);

    for (const set of SETS) {
        deleteGroup(blocks, set);
        if (set === "Colors:Header" && !scheme["Colors:Header"]) continue;
        const source = scheme[set] || {};
        const out = {};
        for (const role of ROLES) {
            if (hasAccent && ACCENT_ROLES.includes(role)) {
                if (role === "ForegroundLink") {
                    // links stay readable
                    let readable = accentColor;
                    const bg = color(source["BackgroundNormal"]) || BLACK;
                    if (contrastRatio(bg, readable) < 5)
                        readable = luma(readable) > luma(bg) ? lighten(readable) : darken(readable);
                    out[role] = colorText(readable);
                } else {
                    out[role] = colorText(accentColor);
                }
            } else if (hasAccent && tintAccent) {
                const base = color(source[role]);
                if (base) out[role] = colorText(tinted(base));
            } else if (source[role] !== undefined) {
                out[role] = source[role];
            }
        }
        if (set === "Colors:Selection" && hasAccent) {
            const bg = accentBackground(accentColor, schemeColor("Colors:View", "BackgroundNormal"));
            out["BackgroundNormal"] = out["BackgroundAlternate"] = colorText(bg);
            out["ForegroundNormal"] = out["ForegroundInactive"] = colorText(accentForeground(bg, true));
        }
        if (set === "Colors:Button" && hasAccent)
            out["BackgroundAlternate"] = colorText(accentBackground(accentColor, schemeColor("Colors:Button", "BackgroundNormal")));

        let inactive = null;
        if (scheme[set + "][Inactive"]) {
            const from = set === "Colors:Header" ? (scheme["Colors:Window"] || {}) : scheme[set + "][Inactive"];
            const src = scheme[set + "][Inactive"];
            inactive = {};
            for (const role of ROLES) {
                if (tintAccent) {
                    const base = color(src[role]);
                    if (base) inactive[role] = colorText(tinted(base));
                } else if (from[role] !== undefined) {
                    inactive[role] = from[role];
                }
            }
        }

        if (set === "Colors:Header" && hasAccent && titlebarAccent) {
            const windowBg = schemeColor("Colors:Window", "BackgroundNormal") || BLACK;
            const active = accentBackground(accentColor, windowBg);
            out["BackgroundNormal"] = colorText(active);
            out["ForegroundNormal"] = colorText(accentForeground(active, true));
            const dim = tinted(windowBg);
            inactive = inactive || {};
            inactive["BackgroundNormal"] = colorText(dim);
            inactive["ForegroundNormal"] = colorText(accentForeground(dim, false));
        }

        setKeys(blocks, set, out);
        if (inactive) setKeys(blocks, set + "][Inactive", inactive);
    }

    // Window title bars: the scheme's, or its header colors
    const wm = scheme["WM"] || {};
    const header = scheme["Colors:Header"] || scheme["Colors:Window"] || {};
    const headerInactive = scheme["Colors:Header][Inactive"] || header;
    const wmOut = {
        activeBackground: wm["activeBackground"] || header["BackgroundNormal"],
        activeForeground: wm["activeForeground"] || header["ForegroundNormal"],
        inactiveBackground: wm["inactiveBackground"] || headerInactive["BackgroundNormal"],
        inactiveForeground: wm["inactiveForeground"] || headerInactive["ForegroundNormal"],
        activeBlend: wm["activeBlend"] || header["BackgroundNormal"],
        inactiveBlend: wm["inactiveBlend"] || headerInactive["BackgroundNormal"],
    };
    if (hasAccent && (tintAccent || titlebarAccent)) {
        const windowBg = schemeColor("Colors:Window", "BackgroundNormal") || BLACK;
        if (tintAccent) {
            const dim = tinted(windowBg);
            if (!titlebarAccent) {
                wmOut.activeBackground = colorText(dim);
                wmOut.activeForeground = colorText(accentForeground(dim, true));
            }
            wmOut.inactiveBackground = colorText(dim);
            wmOut.inactiveForeground = colorText(accentForeground(dim, false));
        }
        if (titlebarAccent) {
            const active = accentBackground(accentColor, windowBg);
            wmOut.activeBackground = colorText(active);
            wmOut.activeForeground = colorText(accentForeground(active, true));
        }
    }
    for (const k in wmOut)
        if (wmOut[k] === undefined) delete wmOut[k];
    setKeys(blocks, "WM", wmOut);

    const kde = scheme["KDE"] || {};
    setKeys(blocks, "KDE", {
        frameContrast: kde["frameContrast"] !== undefined ? kde["frameContrast"] : "0.2",
        contrast: kde["contrast"] !== undefined ? kde["contrast"] : "7",
    });

    for (const group of ["ColorEffects:Inactive", "ColorEffects:Disabled"]) {
        const from = scheme[group] || {};
        const out = {};
        for (const k of EFFECTS) out[k] = from[k] !== undefined ? from[k] : "";
        setKeys(blocks, group, out);
    }

    const gen = writeGeneral === false ? {} : { ColorScheme: name, AccentColor: hasAccent ? colorText(accentColor) : null };
    if (hash) gen["ColorSchemeHash"] = hash;
    setKeys(blocks, "General", gen);
    return stringify(blocks);
}

// The colors to show a scheme with: { window, view, text, selection }
function preview(schemeText) {
    const s = read(schemeText);
    const pick = (g, k, fallback) => {
        const c = color((s[g] || {})[k]);
        return c ? hex(c) : fallback;
    };
    return {
        window: pick("Colors:Window", "BackgroundNormal", "#808080"),
        view: pick("Colors:View", "BackgroundNormal", "#808080"),
        text: pick("Colors:Window", "ForegroundNormal", "#000000"),
        selection: pick("Colors:Selection", "BackgroundNormal", "#3daee9"),
        header: pick("Colors:Header", "BackgroundNormal", pick("Colors:Window", "BackgroundNormal", "#808080")),
    };
}

// ---------------------------------------------------------------- apps without Plasma

// Without Plasma's platform theme (plasma-integration), qt6ct sets the look
// of Qt apps, and KDE apps take their colors from the scheme kdeglobals
// names under [UiSettings]. Both get the colors kdeglobals has, worked out
// as KDE's KColorScheme does.

// More of KDE's KColorUtils
function kdeMix(c1, c2, bias) {
    if (!(bias > 0)) return c1;
    if (bias >= 1) return c2;
    const a1 = c1.a / 255, a2 = c2.a / 255;
    const a = a1 + (a2 - a1) * bias;
    if (a <= 0) return { r: 0, g: 0, b: 0, a: 0 };
    const ch = (v1, v2) => {
        const p1 = v1 / 255 * a1, p2 = v2 / 255 * a2;
        return Math.round(Math.max(0, Math.min(1, p1 + (p2 - p1) * bias)) / a * 255);
    };
    return { r: ch(c1.r, c2.r), g: ch(c1.g, c2.g), b: ch(c1.b, c2.b), a: Math.round(a * 255) };
}

function kdeShade(c, ky, kc) {
    const k = toHCY(c);
    k.y = norm(k.y + ky);
    k.c = norm(k.c + (kc || 0));
    return fromHCY(k);
}

function kdeTint(base, c, amount) {
    if (!(amount > 0)) return base;
    if (amount >= 1) return c;
    const ratio = (y1, y2) => y1 > y2 ? (y1 + 0.05) / (y2 + 0.05) : (y2 + 0.05) / (y1 + 0.05);
    const baseLuma = luma(base);
    const goal = 1 + (ratio(baseLuma, luma(c)) + 1) * amount * amount * amount;
    const at = x => {
        const k = toHCY(kdeMix(base, c, Math.pow(x, 0.3)));
        k.y = baseLuma + (k.y - baseLuma) * x;
        return k;
    };
    let u = 1, l = 0, a = 0.5;
    for (let i = 12; i; --i) {
        a = 0.5 * (l + u);
        if (ratio(baseLuma, at(a).y) > goal) u = a;
        else l = a;
    }
    return fromHCY(at(a));
}

// KDE's own colors for keys a scheme leaves out (Breeze Light)
const DEFAULT_COLORS = {
    //                 background     alternate      text           inactive       active         link           visited
    "Colors:View":      ["255,255,255", "247,247,247", "35,38,41", "112,125,138", "61,174,233", "41,128,185", "155,89,182"],
    "Colors:Window":    ["239,240,241", "227,229,231", "35,38,41", "112,125,138", "61,174,233", "41,128,185", "155,89,182"],
    "Colors:Button":    ["252,252,252", "163,212,250", "35,38,41", "112,125,138", "61,174,233", "41,128,185", "155,89,182"],
    "Colors:Selection": ["61,174,233", "163,212,250", "255,255,255", "112,125,138", "255,255,255", "253,188,75", "155,89,182"],
    "Colors:Tooltip":   ["247,247,247", "239,240,241", "35,38,41", "112,125,138", "61,174,233", "41,128,185", "155,89,182"],
};
const COLOR_KEYS = ["BackgroundNormal", "BackgroundAlternate", "ForegroundNormal", "ForegroundInactive",
                    "ForegroundActive", "ForegroundLink", "ForegroundVisited"];

// A value KDE reads as missing when it is empty
function entry(group, key) {
    const v = (group || {})[key];
    return v === undefined || String(v).trim() === "" ? undefined : v;
}

// How a color changes in inactive windows or on disabled controls
// (KColorScheme's StateEffects), or null for no change
function stateEffects(g, state) {
    const disabled = state === "disabled";
    const cfg = g[disabled ? "ColorEffects:Disabled" : "ColorEffects:Inactive"] || {};
    if (!bool(entry(cfg, "Enable"), disabled)) return null;
    const num = (k, d) => {
        const v = parseFloat(entry(cfg, k));
        return isNaN(v) ? d : v;
    };
    const e = {
        intensity: num("IntensityEffect", disabled ? 2 : 0),
        intensityAmount: num("IntensityAmount", disabled ? 0.10 : 0),
        color: num("ColorEffect", disabled ? 0 : 1),
        colorAmount: num("ColorAmount", disabled ? 0 : -0.9),
        contrast: num("ContrastEffect", disabled ? 1 : 2),
        contrastAmount: num("ContrastAmount", disabled ? 0.65 : 0.25),
        with: { r: 0, g: 0, b: 0, a: 0 },
    };
    if (e.color > 0) e.with = color(entry(cfg, "Color")) || (disabled ? color("56,56,56") : color("112,111,110"));
    return e;
}

function backgroundEffect(e, c) {
    if (e.intensity === 1) c = kdeShade(c, e.intensityAmount);
    else if (e.intensity === 2) c = darken(c, e.intensityAmount);
    else if (e.intensity === 3) c = lighten(c, e.intensityAmount);
    if (e.color === 1) c = darken(c, 0, 1 - e.colorAmount);
    else if (e.color === 2) c = kdeMix(c, e.with, e.colorAmount);
    else if (e.color === 3) c = kdeTint(c, e.with, e.colorAmount);
    return c;
}

function foregroundEffect(e, c, background) {
    if (e.contrast === 1) c = kdeMix(c, background, e.contrastAmount);
    else if (e.contrast === 2) c = kdeTint(c, background, e.contrastAmount);
    return backgroundEffect(e, c);
}

// One color set ("Colors:View", ...) in one state ("active", "inactive",
// "disabled"): { BackgroundNormal: {r,g,b,a}, ... }, as KColorScheme has it
function colorSet(g, set, state) {
    let name = set, defaults = set, tintWith = null;
    if (set === "Colors:Selection" && state !== "active") {
        const effects = g["ColorEffects:Inactive"] || {};
        const changeSelection = bool(entry(effects, "ChangeSelectionColor"), bool(entry(effects, "Enable"), true));
        if (state === "disabled" || changeSelection) {
            name = defaults = "Colors:Window";
            if (state === "inactive")
                tintWith = color(entry(g["Colors:Selection"], "BackgroundNormal")) || color(DEFAULT_COLORS["Colors:Selection"][0]);
        }
    }
    let cfg = g[name] || {};
    if (state === "inactive" && g[name + "][Inactive"]) cfg = g[name + "][Inactive"];

    const out = {};
    COLOR_KEYS.forEach((key, i) => {
        out[key] = color(entry(cfg, key)) || color(DEFAULT_COLORS[defaults][i]);
    });
    if (tintWith) {
        out.BackgroundNormal = kdeTint(out.BackgroundNormal, tintWith, 0.4);
        out.BackgroundAlternate = kdeTint(out.BackgroundAlternate, tintWith, 0.4);
    }
    const e = state === "active" ? null : stateEffects(g, state);
    if (e) {
        for (const key of COLOR_KEYS)
            if (key.startsWith("Foreground")) out[key] = foregroundEffect(e, out[key], out.BackgroundNormal);
        out.BackgroundNormal = backgroundEffect(e, out.BackgroundNormal);
        out.BackgroundAlternate = backgroundEffect(e, out.BackgroundAlternate);
    }
    return out;
}

// The lighter and darker shades of a color (KColorScheme::shade):
// "light", "midlight", "mid", "dark" or "shadow"
function shadeOf(c, role, contrast) {
    contrast = isNaN(contrast) ? 1 : Math.max(-1, Math.min(1, contrast));
    const y = luma(c), yi = 1 - y;
    if (y < 0.006) {
        if (role === "light") return kdeShade(c, 0.05 + 0.95 * contrast);
        if (role === "mid") return kdeShade(c, 0.01 + 0.20 * contrast);
        if (role === "dark") return kdeShade(c, 0.02 + 0.40 * contrast);
        return kdeShade(c, 0.03 + 0.60 * contrast);
    }
    if (y > 0.93) {
        if (role === "midlight") return kdeShade(c, -0.02 - 0.20 * contrast);
        if (role === "dark") return kdeShade(c, -0.06 - 0.60 * contrast);
        if (role === "shadow") return kdeShade(c, -0.10 - 0.90 * contrast);
        return kdeShade(c, -0.04 - 0.40 * contrast);
    }
    const lightAmount = (0.05 + y * 0.55) * (0.25 + contrast * 0.75);
    const darkAmount = -y * (0.55 + contrast * 0.35);
    if (role === "light") return kdeShade(c, lightAmount);
    if (role === "midlight") return kdeShade(c, (0.15 + 0.35 * yi) * lightAmount);
    if (role === "mid") return kdeShade(c, (0.35 + 0.15 * y) * darkAmount);
    if (role === "dark") return kdeShade(c, darkAmount);
    return darken(kdeShade(c, darkAmount), 0.5 + 0.3 * y);
}

// The palette Qt apps get from kdeglobals (KColorScheme's
// createApplicationPalette): { active, inactive, disabled }, each the 22
// colors in Qt's order, as "#aarrggbb"
function appPalette(globalsText) {
    const g = read(globalsText);
    const setContrast = parseFloat(entry(g["KDE"], "contrast"));
    const contrast = 0.1 * (isNaN(setContrast) ? 7 : setContrast);
    const tooltip = colorSet(g, "Colors:Tooltip", "active");
    const argb = c => "#" + ("0" + c.a.toString(16)).slice(-2) + hex(c).slice(1);
    const out = {};
    for (const state of ["active", "inactive", "disabled"]) {
        const view = colorSet(g, "Colors:View", state);
        const win = colorSet(g, "Colors:Window", state);
        const button = colorSet(g, "Colors:Button", state);
        const selection = colorSet(g, "Colors:Selection", state);
        const shade = role => shadeOf(win.BackgroundNormal, role, contrast);
        out[state] = [
            win.ForegroundNormal,           // WindowText
            button.BackgroundNormal,        // Button
            shade("light"),                 // Light
            shade("midlight"),              // Midlight
            shade("dark"),                  // Dark
            shade("mid"),                   // Mid
            view.ForegroundNormal,          // Text
            WHITE,                          // BrightText
            button.ForegroundNormal,        // ButtonText
            view.BackgroundNormal,          // Base
            win.BackgroundNormal,           // Window
            shade("shadow"),                // Shadow
            selection.BackgroundNormal,     // Highlight
            selection.ForegroundNormal,     // HighlightedText
            view.ForegroundLink,            // Link
            view.ForegroundVisited,         // LinkVisited
            view.BackgroundAlternate,       // AlternateBase
            BLACK,                          // NoRole
            tooltip.BackgroundNormal,       // ToolTipBase
            tooltip.ForegroundNormal,       // ToolTipText
            view.ForegroundInactive,        // PlaceholderText
            selection.BackgroundNormal,     // Accent
        ].map(argb);
    }
    return out;
}

// qt6ct's color scheme file, with the palette kdeglobals gives
function qt6ctColors(globalsText) {
    const p = appPalette(globalsText);
    return "# Written by Kirkshell from your colors (Kirkshell Settings > Appearance)\n" +
           "[ColorScheme]\n" +
           "active_colors=" + p.active.join(", ") + "\n" +
           "inactive_colors=" + p.inactive.join(", ") + "\n" +
           "disabled_colors=" + p.disabled.join(", ") + "\n";
}

// A color scheme with the colors kdeglobals has (its accent color too),
// for KDE apps to use without Plasma
function currentScheme(globalsText, name) {
    const blocks = parse(globalsText);
    let out = "[General]\nName=" + name + "\n";
    for (const b of blocks) {
        if (b.name === null) continue;
        let lines = b.lines.filter(l => keyOf(l) !== null);
        if (b.name === "KDE") lines = lines.filter(l => keyOf(l) === "contrast");
        else if (!/^(Colors:|ColorEffects:|WM$)/.test(b.name)) continue;
        if (lines.length > 0) out += "\n[" + b.name + "]\n" + lines.join("\n") + "\n";
    }
    return out;
}

// QSettings' way of writing a value with commas: in quotes
function quoted(text) {
    return '"' + String(text).replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
}

// qt6ct.conf with the colors, icons and fonts from Kirkshell Settings in it:
//  { colors: path of the color scheme file, icons, font, fixed }. Breeze,
// KDE's button order and shortcuts and the shared file dialog are put in
// only where nothing is set, so that changes made in qt6ct stay.
function qt6ctConfig(oldText, s) {
    const blocks = parse(oldText || "");
    const old = read(oldText || "");
    setKeys(blocks, "Appearance", { custom_palette: "true", color_scheme_path: s.colors, icon_theme: s.icons });
    setKeys(blocks, "Fonts", { general: quoted(s.font), fixed: quoted(s.fixed) });
    const defaults = {
        Appearance: { style: "Breeze", standard_dialogs: "xdgdesktopportal" },
        Interface: { buttonbox_layout: "2", keyboard_scheme: "3" },
    };
    for (const group in defaults) {
        const missing = {};
        for (const key in defaults[group])
            if (entry(old[group], key) === undefined) missing[key] = defaults[group][key];
        if (Object.keys(missing).length > 0) setKeys(blocks, group, missing);
    }
    return stringify(blocks);
}

// What Konsole's settings (konsolerc) need for its bars to have the colors.
// The first time it runs, Konsole brings settings over from older versions,
// and leaves itself a color scheme without a name: Breeze's light one,
// whatever the colors are. "clear": take that out; "done": there is nothing
// to bring over, so say that it is done.
function konsoleFix(text) {
    const rc = read(text || "");
    const own = rc.UiSettings || {};
    if (own.ColorScheme === "") return "clear";
    const old = own.WindowColorScheme !== undefined || (rc.KonsoleWindow || {}).SaveGeometryOnExit !== undefined;
    return old || (rc.General || {}).ConfigVersion !== undefined ? "" : "done";
}
