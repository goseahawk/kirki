import QtQuick
import "../quickshell/common/contrast.js" as Contrast
import "../quickshell/services/kconfig.js" as KConfig

// Checks that words are easy to read in light and dark mode, whatever the
// accent color (quickshell/common/contrast.js). From the repository folder:
//   QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qml tests/contrast-test.qml
QtObject {
    id: test

    property int checks: 0
    property int failures: 0

    readonly property color black: "black"
    readonly property color white: "white"

    // The Kirkus colors, and pop-ups as Theme.qml makes them
    readonly property var looks: [
        { name: "dark", dark: true, window: "31,32,37", text: "243,239,230", surface: "30,31,36", alpha: 0.8,
          words: { gray: "162,158,149", red: "240,112,102", green: "120,190,130", orange: "242,169,59" } },
        { name: "light", dark: false, window: "243,239,230", text: "22,23,27", surface: "248,245,240", alpha: 0.9,
          words: { gray: "95,91,82", red: "176,48,38", green: "40,110,45", orange: "140,86,10" } }
    ]

    // The ones to pick from in Kirkshell Settings > Appearance
    readonly property var accents: ["#9b6ef3", "#3d8fe9", "#12a594", "#46a758", "#f2a93b", "#e9643a", "#e5484d", "#e93a9a", "#8b8d98"]

    function check(ok, what) {
        checks++;
        if (!ok) {
            failures++;
            console.warn("FAIL: " + what);
        }
    }

    // A color as kdeglobals has it ("r,g,b")
    function color(text) {
        const c = KConfig.color(text);
        return Qt.rgba(c.r / 255, c.g / 255, c.b / 255, 1);
    }

    function kde(c) {
        return [c.r, c.g, c.b].map(v => Math.round(v * 255)).join(",");
    }

    // The color of words on the accent color, as Kirkshell Settings puts it
    // into kdeglobals
    function inkOn(look, accent) {
        const scheme = "[Colors:Window]\nBackgroundNormal=" + look.window + "\nForegroundNormal=" + look.text
                     + "\n\n[Colors:Selection]\nBackgroundNormal=242,169,59\nForegroundNormal=22,23,27\n";
        const globals = KConfig.read(KConfig.applyScheme("", scheme, "Pretend", kde(accent), "abc123", true));
        return color(globals["Colors:Selection"]["ForegroundNormal"]);
    }

    // The worst contrast an accent color gives, and where
    function worst(look, accent) {
        const text = color(look.text);
        const surface = color(look.surface);
        const ink = inkOn(look, accent);
        const fill = Contrast.fill(accent, ink);
        const away = Contrast.away(ink);
        const words = Contrast.words(accent, text, Contrast.hardest(surface, look.alpha, text, look.dark));
        const all = [
            ["words on it", Contrast.contrast(fill, ink)],
            ["words on it, pointed at", Contrast.contrast(Contrast.mix(fill, away, 0.1), ink)],
            ["words on it, pressed", Contrast.contrast(Contrast.mix(fill, away, 0.2), ink)],
            ["words in it, on a see-through pop-up", Contrast.contrast(words, Contrast.hardest(surface, look.alpha, text, look.dark))],
            ["words in it, on a pop-up", Contrast.contrast(words, surface)],
            ["words in it, in a window", Contrast.contrast(words, color(look.window))]
        ];
        return all.reduce((a, b) => b[1] < a[1] ? b : a);
    }

    Component.onCompleted: {
        check(Math.abs(Contrast.contrast(black, white) - 21) < 0.001, "black on white: 21");
        check(Math.abs(Contrast.contrast(Qt.color("#777777"), white) - 4.48) < 0.005, "gray on white, as WCAG has it: 4.48");
        check(Contrast.contrast(white, white) === 1, "white on white: 1");

        for (const look of looks) {
            const text = color(look.text);
            const hardest = Contrast.hardest(color(look.surface), look.alpha, text, look.dark);
            for (const name in look.words) {
                const c = Contrast.contrast(Contrast.words(color(look.words[name]), text, hardest), hardest);
                check(c >= 4.5, look.name + ": " + name + " words, over a " + (look.dark ? "white" : "black") + " window: " + c.toFixed(2));
            }
            for (const a of accents) {
                const [where, c] = worst(look, Qt.color(a));
                check(c >= 4.5, look.name + ", " + a + ": " + where + ": " + c.toFixed(2));
            }
            // any color can be picked
            let low = ["", 21], from = "";
            for (let h = 0; h < 24; h++) for (let s = 0; s <= 4; s++) for (let l = 1; l < 20; l += 2) {
                const a = Qt.hsla(h / 24, s / 4, l / 20, 1);
                const w = worst(look, a);
                if (w[1] < low[1]) { low = w; from = String(a); }
            }
            check(low[1] >= 4.5, look.name + ", any color: " + low[0] + " with " + from + ": " + low[1].toFixed(2));
        }

        // changed only where it has to be, and still the same color
        const purple = Qt.color("#9b6ef3"), orange = Qt.color("#f2a93b");
        check(String(Contrast.fill(orange, black)) === String(orange), "orange behind black words: as it is");
        check(String(Contrast.fill(purple, black)) === String(purple), "purple behind black words: as it is");
        const deep = Contrast.fill(purple, white);
        check(deep.hslLightness < purple.hslLightness && deep.hslLightness > purple.hslLightness - 0.1, "purple behind white words: a little deeper (" + deep + ")");
        check(Math.abs(deep.hslHue - purple.hslHue) < 0.01, "purple behind white words: still purple");
        check(String(Contrast.words(white, white, black)) === String(white), "white words on black: as they are");

        console.warn(checks + " checks, " + failures + " failed");
        Qt.exit(failures === 0 ? 0 : 1);
    }
}
