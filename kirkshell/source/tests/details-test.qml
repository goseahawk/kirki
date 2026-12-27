import QtQuick
import "../quickshell/common"
import "../quickshell/services/words.js" as Words

// Checks sums typed into the launcher, how long the battery lasts, the text
// of notifications (quickshell/services/words.js), and the steps that a
// scroll wheel and a touchpad make (quickshell/common/WheelSteps.qml). From
// the repository folder:
//   QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qml tests/details-test.qml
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

    function sums() {
        for (const [typed, point, answer] of [
            ["12 * 4.5", ".", "54"],
            ["1,500 + 200", ".", "1700"],
            ["1,234,567.5 * 2", ".", "2469135"],
            ["1.500 + 200", ",", "1700"],
            ["1.500,5 + 200", ",", "1700,5"],
            ["3,5 * 2", ",", "7"],
            // (a comma typed as the decimal point all the same)
            ["3,5 * 2", ".", "7"],
            ["0,125 * 8", ".", "1"],
            ["1.500 * 2", ".", "3"],
            ["0.1 + 0.2", ".", "0.3"],
            ["10/4", ",", "2,5"],
            ["100-20", ".", "80"],
            ["5 + -3", ".", "2"],
            ["(3+4)^2", ".", "49"],
            ["6×7", ".", "42"],
            ["84÷2=", ".", "42"],
            ["9 − 4", ".", "5"],
            ["007 + 1", ".", "8"],
            ["10 % 4", ".", "2"],
            ["=-5", ".", "-5"],
            ["=2026-12-26", ".", "1988"],
            // Not sums
            ["-5", ".", null],
            ["2026-12-26", ".", null],
            ["26.12.2026", ",", null],
            ["12/26/2026", ".", null],
            ["42", ".", null],
            ["1,500", ".", null],
            ["10%", ".", null],
            ["5 +", ".", null],
            ["1/0", ".", null],
            ["2(3+4)", ".", null],
            ["()", ".", null],
            ["a+b", ".", null],
            ["c++", ".", null],
        ]) check("the sum " + typed, answer, Words.sum(typed, point));
    }

    function durations() {
        for (const [secs, text] of [[20, "1 min"], [90, "2 min"], [3540, "59 min"], [3580, "1:00"], [3600, "1:00"],
                                    [4800, "1:20"], [7199, "2:00"], [36300, "10:05"]])
            check(secs + " seconds", text, Words.duration(secs));
    }

    function notifications() {
        for (const [sent, shown] of [
            ["Two\nlines\n", "Two<br>lines"],
            ["a <b>bold</b> word", "a <b>bold</b> word"],
            ['<a href="https://example.org/?a=1&amp;b=2">here</a>', '<a href="https://example.org/?a=1&amp;b=2">here</a>'],
            ["A < B & C", "A &lt; B &amp; C"],
            ["Tom &amp; Ana &#39;s", "Tom &amp; Ana &#39;s"],
            ["std::vector<int> <3", "std::vector&lt;int> &lt;3"],
            ["one<br/>two", "one<br/>two"],
            ['<img src="https://example.org/a.png" alt="A cat"> sent', "A cat sent"],
            ['<img src="https://example.org/a.png"/>', ""],
            ["<script>x</script>", "&lt;script>x&lt;/script>"],
        ]) check("the text " + sent, shown, Words.notification(sent));
    }

    property WheelSteps steps: WheelSteps {}
    property WheelSteps far: WheelSteps { fingers: 600; sideways: true }

    // What a wheel turned by x and y sends; phase: 0 a wheel, 1 fingers go
    // down on a touchpad, 2 they move, 3 they go up
    function turn(counter, y, phase, x) {
        return counter.take({ angleDelta: Qt.point(x || 0, y), phase: phase });
    }

    function wheels() {
        check("a wheel, up", 1, turn(steps, 120, 0));
        check("a wheel, down fast", -3, turn(steps, -360, 0));
        // (wheels with small steps)
        check("half a step", 0, turn(steps, 60, 0));
        check("the other half", 1, turn(steps, 60, 0));
        check("half a step up", 0, turn(steps, 60, 0));
        check("then half down", 0, turn(steps, -60, 0));
        check("and half down", -1, turn(steps, -60, 0));

        check("fingers down", 0, turn(steps, 0, 1));
        let n = 0;
        for (let i = 0; i < 20; i++) n += turn(steps, -36, 2);
        check("fingers 60 pixels down", -3, n);
        check("fingers up", 0, turn(steps, 0, 3));
        turn(steps, -200, 2);
        turn(steps, 0, 1);
        check("a new swipe starts anew", 0, turn(steps, -200, 2));

        check("sideways where it doesn't count", 0, turn(steps, 40, 0, -480));
        check("sideways where it does", -1, turn(far, 0, 0, -120));
        check("fingers sideways", 0, turn(far, 0, 2, -480));
        check("fingers further sideways", -1, turn(far, 0, 2, -120));
    }

    Component.onCompleted: {
        sums();
        durations();
        notifications();
        wheels();
        console.warn(checks + " checks, " + failures + " failed");
        Qt.exit(failures === 0 ? 0 : 1);
    }
}
