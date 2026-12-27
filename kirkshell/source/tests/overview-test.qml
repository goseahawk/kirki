import QtQuick
import "../quickshell/overview/layout.js" as Layout

// Checks for where the window overview puts the windows
// (quickshell/overview/layout.js). From the repository folder:
//   QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qml tests/overview-test.qml
QtObject {
    id: test

    property int checks: 0
    property int failures: 0

    readonly property var area: ({ x: 45, y: 45, w: 1350, h: 810 })
    readonly property int gap: 24
    readonly property int label: 52

    function check(ok, what) {
        checks++;
        if (!ok) {
            failures++;
            console.warn("FAIL: " + what);
        }
    }

    function win(x, y, w, h) {
        return { x: x, y: y, w: w, h: h };
    }

    // The places, as rectangles (with the room for the icon under each)
    function boxes(wins, places) {
        return places.map((p, i) => ({ x: p.x, y: p.y, w: wins[i].w * p.scale, h: wins[i].h * p.scale + label, s: p.scale }));
    }

    function apart(a, b) {
        return a.x + a.w + gap - 1 <= b.x || b.x + b.w + gap - 1 <= a.x
            || a.y + a.h + gap - 1 <= b.y || b.y + b.h + gap - 1 <= a.y;
    }

    // Everything one layout must do
    function sound(wins, what) {
        const places = Layout.arrange(wins, area, gap, label, 0.88);
        check(places.length === wins.length, what + ": a place for each window");
        const b = boxes(wins, places);
        let inside = true;
        let separate = true;
        let same = true;
        for (let i = 0; i < b.length; i++) {
            if (b[i].x < area.x - 1 || b[i].y < area.y - 1 || b[i].x + b[i].w > area.x + area.w + 1
                || b[i].y + b[i].h > area.y + area.h + 1) inside = false;
            if (b[i].s !== b[0].s || b[i].s > 0.88) same = false;
            for (let j = i + 1; j < b.length; j++)
                if (!apart(b[i], b[j])) separate = false;
        }
        check(inside, what + ": all on the screen");
        check(separate, what + ": none on top of another");
        check(same, what + ": all made smaller the same, never bigger");
        return b;
    }

    Component.onCompleted: {
        check(Layout.arrange([], area, gap, label, 0.88).length === 0, "no windows: nothing to place");

        // one window filling the screen: a little smaller, in the middle
        let b = sound([win(0, 0, 1440, 856)], "one big window");
        check(Math.abs(b[0].s - 0.88) < 1e-9, "one big window: made a little smaller (" + b[0].s + ")");
        check(Math.abs(b[0].x + b[0].w / 2 - 720) <= 1, "one big window: in the middle");

        // two side by side stay side by side
        let wins = [win(760, 100, 640, 700), win(40, 100, 640, 700)];
        b = sound(wins, "two windows");
        check(b[1].x < b[0].x && Math.abs(b[0].y - b[1].y) <= 1, "two windows: the left one stays on the left, in one row");

        // one above the other: the upper one in the upper row
        wins = [win(100, 500, 1200, 380), win(100, 20, 1200, 380)];
        b = sound(wins, "one above the other");
        check(b[1].y < b[0].y, "one above the other: the upper one stays above");

        // six the same size: two rows of three
        wins = [];
        for (let i = 0; i < 6; i++) wins.push(win(60 * i, 40 * i, 800, 600));
        b = sound(wins, "six windows");
        const rows = new Set(b.map(r => Math.round(r.y + (r.h - label) / 2)));
        check(rows.size === 2, "six windows: in two rows (" + rows.size + ")");
        check(b[0].s > 0.4, "six windows: as big as they can be (" + b[0].s + ")");

        // many windows of all sizes
        wins = [];
        for (let i = 0; i < 20; i++) wins.push(win((i * 97) % 900, (i * 53) % 500, 300 + (i * 131) % 900, 200 + (i * 71) % 600));
        sound(wins, "twenty windows");

        // a tall narrow window and a wide one
        sound([win(0, 0, 200, 1400), win(300, 300, 2400, 300)], "odd shapes");

        console.warn(checks + " checks, " + failures + " failed");
        Qt.exit(failures === 0 ? 0 : 1);
    }
}
