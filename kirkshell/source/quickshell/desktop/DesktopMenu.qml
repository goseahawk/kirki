import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common

// A right-click menu on the desktop: at the pointer, above the windows.
// open(build, x, y): build() returns the entries (see MenuList), and is
// asked again when what it reads changes (whether there is something to
// paste, for example).
PanelWindow {
    id: root

    property var build: null
    property real menuX: 0
    property real menuY: 0
    property bool shown: false
    // (room for the shadow)
    readonly property int pad: 18

    function open(builder, x, y) {
        build = builder;
        menuX = x;
        menuY = y;
        shown = true;
        list.current = -1;
        list.forceActiveFocus();
    }

    function close() {
        shown = false;
        build = null;
    }

    visible: shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kirkshell-menu"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    anchors {
        top: true
        left: true
    }

    implicitWidth: list.implicitWidth + pad * 2
    implicitHeight: list.implicitHeight + pad * 2

    // Right of and below the pointer, or left of and above it where there
    // is no room
    margins {
        left: {
            const w = root.screen ? root.screen.width : 1920;
            const x = root.menuX + list.implicitWidth <= w ? root.menuX : root.menuX - list.implicitWidth;
            return Math.round(Math.max(0, Math.min(w - root.implicitWidth, x - root.pad)));
        }
        top: {
            const h = root.screen ? root.screen.height : 1080;
            const y = root.menuY + list.implicitHeight <= h ? root.menuY : root.menuY - list.implicitHeight;
            return Math.round(Math.max(0, Math.min(h - root.implicitHeight, y - root.pad)));
        }
    }

    mask: Region { item: frame }

    HyprlandFocusGrab {
        active: root.shown && Ui.inHyprland
        windows: [root]
        onCleared: root.close()
    }

    Frame {
        id: frame
        x: root.pad
        y: root.pad
        width: list.implicitWidth
        height: list.implicitHeight
        radius: Theme.bigRadius
        color: Theme.glassSurface
    }

    MenuList {
        id: list
        x: root.pad
        y: root.pad
        width: implicitWidth
        height: implicitHeight
        menuWidth: 280
        entries: root.shown && root.build ? root.build() : []
        focus: true
        onTriggered: root.close()
        Keys.onEscapePressed: root.close()
    }
}
