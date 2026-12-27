pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Clipboard history (kept by cliphist), like Plasma's clipboard widget
Singleton {
    id: root

    property var entries: []   // [{ id, text, image }]

    function refresh() {
        lister.running = true;
    }

    function copy(entry) {
        Quickshell.execDetached(["sh", "-c", "cliphist decode \"$1\" | wl-copy", "sh", String(entry.id)]);
    }

    function remove(entry) {
        Quickshell.execDetached(["sh", "-c", "printf '%s\\t\\n' \"$1\" | cliphist delete", "sh", String(entry.id)]);
        entries = entries.filter(e => e.id !== entry.id);
    }

    function clear() {
        Quickshell.execDetached(["cliphist", "wipe"]);
        entries = [];
    }

    Process {
        id: lister
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = [];
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t");
                    if (tab < 0) continue;
                    const id = line.slice(0, tab);
                    const body = line.slice(tab + 1);
                    const image = /^\[\[ binary data .*(png|jpg|jpeg|bmp|webp|gif)/i.test(body);
                    list.push({ id: id, text: body, image: image });
                    if (list.length >= 100) break;
                }
                root.entries = list;
            }
        }
    }
}
