import QtQuick
import Quickshell
import Quickshell.Widgets

// A picture for something: an app, a file, a folder. It is from the icon
// theme (Icons finds it) or a file, with a fallback. (The shell's own icons,
// on its buttons and menus, are drawn: see LineIcon.)
IconImage {
    id: root

    property string name: ""
    property string fallback: ""
    // Whether there is a picture
    readonly property bool found: String(source) !== "" && status !== Image.Error

    implicitSize: 22
    asynchronous: true
    // (no blink when it is drawn again)
    backer.retainWhileLoading: true

    source: {
        let n = name || "";
        // (an app's tray icon is an address with the icon's name in it)
        if (n.startsWith("image://icon/") && !n.includes("?")) n = n.slice(13);
        if (n.startsWith("/")) return "file://" + n;
        if (n.startsWith("file:") || n.startsWith("image:") || n.startsWith("data:") || n.startsWith("qrc:") || n.startsWith("http"))
            return n;
        return Icons.find(n) || Icons.find(fallback);
    }
}
