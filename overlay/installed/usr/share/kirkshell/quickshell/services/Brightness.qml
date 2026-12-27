pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Screen and keyboard backlight (via brightnessctl)
Singleton {
    id: root

    property bool available: false
    property real value: 0          // 0..1
    property bool keyboardAvailable: false
    property real keyboard: 0

    function refresh() {
        if (!reader.running) reader.running = true;
    }

    function set(v) {
        v = Math.max(0.01, Math.min(1, v));
        value = v;
        Quickshell.execDetached(["brightnessctl", "-q", "set", Math.round(v * 100) + "%"]);
    }

    function setKeyboard(v) {
        v = Math.max(0, Math.min(1, v));
        keyboard = v;
        Quickshell.execDetached(["brightnessctl", "-q", "-d", "*::kbd_backlight", "set", Math.round(v * 100) + "%"]);
    }

    // The brightness keys (hypr/kirkshell/binds.lua): a step up (1) or down
    // (-1). The steps look even: they are small ones where it is dark.
    function key(way) {
        screenStep.ask(way);
    }

    function keyboardKey(way) {
        keyboardStep.ask(way);
    }

    Steps {
        id: screenStep
        device: ["-c", "backlight"]
        onDone: v => {
            root.value = v;
            Osd.show("brightness", v, false);
        }
    }

    Steps {
        id: keyboardStep
        device: ["-d", "*::kbd_backlight"]
        onDone: v => {
            root.keyboard = v;
            Osd.show("keyboard", v, false);
        }
    }

    // (one program at a time: a key held down asks for steps faster than
    // that, and the next one takes all of them together)
    component Steps: Process {
        property var device
        property int left: 0
        signal done(real value)

        function ask(way) {
            left += way;
            next();
        }

        function next() {
            if (running || left === 0) return;
            command = ["brightnessctl", "-m", "-e4", "-n2"].concat(device)
                .concat(["set", Math.abs(left) * 5 + "%" + (left > 0 ? "+" : "-")]);
            left = 0;
            running = true;
        }

        stdout: StdioCollector { id: result }
        onExited: {
            // device,class,current,percent,max
            const percent = parseInt(result.text.split("\n")[0].split(",")[3]);
            if (!isNaN(percent)) done(percent / 100);
            next();
        }
    }

    Process {
        id: reader
        running: true
        command: ["sh", "-c", "brightnessctl -m -c backlight 2>/dev/null | head -1; echo '--'; brightnessctl -m -d '*::kbd_backlight' 2>/dev/null | head -1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.split("--");
                const screen = (parts[0] || "").trim().split(",");
                const kbd = (parts[1] || "").trim().split(",");
                root.available = screen.length >= 5;
                if (root.available) root.value = parseInt(screen[3]) / 100;
                root.keyboardAvailable = kbd.length >= 5;
                if (root.keyboardAvailable) root.keyboard = parseInt(kbd[3]) / 100;
            }
        }
    }
}
