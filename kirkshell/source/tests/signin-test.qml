import QtQuick
import "../quickshell/common/signin.js" as Look

// Checks the big clock and the date of the lock and login screens, in the
// formats people use, and the colors of the Kirkus bird
// (quickshell/common/signin.js). From the repository folder:
//   QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qml tests/signin-test.qml
QtObject {
    id: test

    property int checks: 0
    property int failures: 0

    function check(what, expected, got) {
        checks++;
        if (expected !== got) {
            failures++;
            console.warn("FAIL: " + what + ": " + JSON.stringify(got) + " instead of " + JSON.stringify(expected));
        }
    }

    // Without seconds, AM and PM; and it still counts to 12
    function clocks() {
        const morning = new Date(2026, 11, 24, 0, 5, 9), noon = new Date(2026, 11, 24, 12, 0, 0),
              afternoon = new Date(2026, 11, 24, 14, 2, 30);
        for (const [format, a, b, c] of [
            ["HH:mm", "00:05", "12:00", "14:02"],
            ["HH:mm:ss", "00:05", "12:00", "14:02"],
            ["H:mm", "0:05", "12:00", "14:02"],
            ["h:mm AP", "12:05", "12:00", "2:02"],
            ["h:mm Ap", "12:05", "12:00", "2:02"],
            ["h:mm ap", "12:05", "12:00", "2:02"],
            ["h:mm:ss AP", "12:05", "12:00", "2:02"],
            ["hh:mm ap", "12:05", "12:00", "02:02"],
            ["h:mm\u202fAP", "12:05", "12:00", "2:02"],
            // (AM and PM come first in Taiwan and Korea)
            ["Aph:mm", "12:05", "12:00", "2:02"],
            ["AP h:mm:ss", "12:05", "12:00", "2:02"],
            // (dots in Finland and Denmark, words in Quebec and Bulgaria)
            ["H.mm", "0.05", "12.00", "14.02"],
            ["HH.mm.ss", "00.05", "12.00", "14.02"],
            ["HH 'h' mm", "00 h 05", "12 h 00", "14 h 02"],
            ["H:mm 'ч'.", "0:05 ч.", "12:00 ч.", "14:02 ч."]
        ]) {
            check(format + " after midnight", a, Look.bigClock(morning, format));
            check(format + " at noon", b, Look.bigClock(noon, format));
            check(format + " in the afternoon", c, Look.bigClock(afternoon, format));
        }
    }

    // The day before the month where that is usual
    function dates() {
        for (const [short, format] of [
            ["M/d/yy", "dddd, MMMM d"],
            ["yyyy-MM-dd", "dddd, MMMM d"],
            ["yyyy/M/d", "dddd, MMMM d"],
            ["dd/MM/yyyy", "dddd, d MMMM"],
            ["d.M.yy", "dddd, d MMMM"],
            ["dd-MM-yy", "dddd, d MMMM"]
        ]) check(short, format, Look.dateFormat("dddd, MMMM d", short));
        check("a short one", "ddd, d MMM", Look.dateFormat("ddd, MMM d", "dd/MM/yyyy"));
    }

    // Its body and its head in the colors given, the rest as it was
    function birds() {
        const drawing = '<svg><style>.ColorScheme-Text { color: #eeeeee; } .ColorScheme-Other { color: #123456; }</style>'
            + '<rect fill="#010203"/><path class="ColorScheme-Text" d="M 0 0"/><path fill="#ff7700" d="M 1 1"/></svg>';
        const [type, picture] = Look.bird(drawing, "#111111", "#9b6ef3").split(",");
        check("a picture", "data:image/svg+xml", type);
        check("its colors", drawing.replace("#eeeeee", "#111111").replace("#ff7700", "#9b6ef3"), decodeURIComponent(picture));
    }

    Component.onCompleted: {
        clocks();
        dates();
        birds();
        console.warn(checks + " checks, " + failures + " failed");
        Qt.exit(failures === 0 ? 0 : 1);
    }
}
