import QtQuick
import Quickshell
import Quickshell.Io
import "signin.js" as Look

// The Kirkus bird, with its head in the accent color. The theme's picture has
// an orange head and is light, for dark backgrounds (it would hardly show on
// a light panel), so it is colored as it is shown.
Item {
    id: root

    property int size: 22
    property color body: Theme.text
    property color head: Theme.accent
    // The line icon shown without the theme
    property string instead: "layout-grid"

    // The picture itself: from the theme Kirkshell downloaded, or the one of
    // a Kirkus computer
    readonly property string drawing: own.text() || shared.text()

    implicitWidth: size
    implicitHeight: size

    KIcon {
        visible: root.drawing !== ""
        name: root.drawing !== "" ? Look.bird(root.drawing, root.body, root.head) : ""
        implicitSize: root.size
    }

    LineIcon {
        anchors.centerIn: parent
        visible: root.drawing === ""
        name: root.drawing === "" ? root.instead : ""
        size: Math.round(root.size * 0.8)
        color: root.body
    }

    FileView {
        id: own
        path: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/icons/hicolor/scalable/apps/kirkus-mark.svg"
        // (a small file, read before the panel is first drawn)
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: shared
        path: "/usr/share/icons/hicolor/scalable/apps/kirkus-mark.svg"
        blockLoading: true
        printErrors: false
    }
}
