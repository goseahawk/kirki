import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.desktop
import qs.services

// The desktop background: the picture set in Kirkshell's settings, or the
// default one (bin/kirkshell-wallpaper finds it). The desktop's icons and
// menu are drawn on it.
PanelWindow {
    id: root

    required property var modelData
    property string file: ""
    // Whether it is a bright picture, on the whole: names of files on it are
    // dark then, not white
    readonly property bool bright: {
        const c = average.colors[0];
        return c ? 0.3 * c.r + 0.59 * c.g + 0.11 * c.b > 0.55 : !Theme.dark;
    }

    // The screen's size in its own pixels
    readonly property size pixels: Qt.size(Math.round((screen ? screen.width : 1920) * devicePixelRatio),
                                           Math.round((screen ? screen.height : 1080) * devicePixelRatio))

    screen: modelData
    color: Theme.view
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "kirkshell-wallpaper"
    // (the desktop takes the keyboard when it is clicked)
    WlrLayershell.keyboardFocus: !desktop.wantKeys ? WlrKeyboardFocus.None
        : desktop.keysKick ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Drawn only when something on it changes. Qt draws every window of the
    // shell again each time anything starts to move in one of them (a button
    // under the pointer, a pop-up opening), and Hyprland then the whole
    // screen, with all that is blurred over it. So what is drawn here waits
    // until wake() is called, and then goes on for a moment (things fade in
    // and move into place), counted from the first picture that made it to the
    // screen: a screen that is off or covered takes none.
    updatesEnabled: !drawn || awake.running || loginPicture.active
    property bool drawn: false

    function wake() {
        drawn = false;
        // (now, or it would wait for the next thing to move somewhere)
        const window = image.Window.window;
        if (window) window.update();
    }

    // (whatever changes how it looks; the files on it say so themselves. That
    // it wants the keyboard also reaches Hyprland with a new picture only.)
    readonly property var look: [file, bright, image.status, width, height, devicePixelRatio, backingWindowVisible,
        Theme.scheme, Theme.iconRevision, WlrLayershell.keyboardFocus]
    onLookChanged: wake()

    Connections {
        target: image.Window.window
        function onAfterAnimating() {
            if (root.drawn) return;
            awake.restart();
            root.drawn = true;
        }
    }

    Timer {
        id: awake
        interval: 1000
    }

    function resolve() {
        resolver.running = false;
        resolver.running = true;
    }

    // (once for what changes together)
    Component.onCompleted: Qt.callLater(resolve)
    onPixelsChanged: Qt.callLater(resolve)

    Connections {
        target: Settings
        function onWallpaperChanged() { Qt.callLater(root.resolve); }
    }

    Connections {
        target: Theme
        function onDarkChanged() { Qt.callLater(root.resolve); }
    }

    Process {
        id: resolver
        command: [Quickshell.shellDir + "/../bin/kirkshell-wallpaper", Theme.dark ? "dark" : "light",
                  root.pixels.width + "x" + root.pixels.height, Settings.wallpaper]
        stdout: StdioCollector {
            onStreamFinished: {
                const [shown, dark] = text.trim().split("\n");
                root.file = shown;
                // (others show it too)
                if (root.screen) Overview.setWallpaper(root.screen.name, shown, root.pixels, dark || shown);
            }
        }
    }

    // (all of the picture's colors in one)
    ColorQuantizer {
        id: average
        source: root.file !== "" ? "file://" + root.file : ""
        depth: 0
        rescaleSize: 64
    }

    // (under it: a picture for the login screen being drawn)
    Loader {
        id: loginPicture
        active: LoginScreen.drawing !== "" && root.screen === LoginScreen.screen
        sourceComponent: LoginPicture {
            width: root.width
            height: root.height
            screenName: root.screen.name
            density: root.devicePixelRatio
        }
    }

    // (the window overview shows it too, and the two share it as long as they
    // ask for the same source, sourceSize and fillMode)
    Image {
        id: image
        anchors.fill: parent
        source: root.file !== "" ? "file://" + root.file : ""
        fillMode: Image.PreserveAspectCrop
        sourceSize: root.pixels
        asynchronous: true
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 400 } }
    }

    Desktop {
        id: desktop
        anchors.fill: parent
        screen: root.screen
        bright: root.bright
        onChanged: root.wake()
    }
}
