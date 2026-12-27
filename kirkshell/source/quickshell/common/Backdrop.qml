import QtQuick
import QtQuick.Effects
import Quickshell
import qs.services

// A screen's wallpaper (the dark version, if it has one), blurred and dimmed,
// behind the lock screen (the login screen gets a copy of it:
// services/LoginScreen.qml). Bright pictures are dimmed more, so that light
// words on them are easy to read. Plain with Reduce transparency on, and until
// the picture is there.
Item {
    id: root

    required property string screenName
    // How much of a dark picture's light is left (0 to 1)
    property real brightness: 0.8

    readonly property string file: Theme.glass ? Overview.darkWallpapers[screenName] || "" : ""
    readonly property string source: file !== "" ? "file://" + file : ""
    // The blurred picture itself, and whether it is there, or can't be shown
    readonly property alias picture: blurred
    readonly property bool ready: image.status === Image.Ready && brightest >= 0
    readonly property bool failed: image.status === Image.Error

    // How bright the picture's brightest parts are (0 to 1), from a few
    // colors that stand for all of it; -1 until they are known
    readonly property real brightest: {
        let most = -1;
        for (const c of palette.colors) most = Math.max(most, 0.3 * c.r + 0.59 * c.g + 0.11 * c.b);
        return most;
    }

    // It is blurred at a quarter of its size: that looks the same, and gives
    // older graphics far less to do
    readonly property int shrink: 4
    // (more than the screen shows, so the blur has no edges in sight)
    readonly property int spare: 12

    clip: true

    ColorQuantizer {
        id: palette
        source: root.source
        depth: 3
        rescaleSize: 64
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.ink
    }

    Item {
        id: blurred
        x: -root.spare * root.shrink
        y: x
        width: Math.ceil(root.width / root.shrink) + 2 * root.spare
        height: Math.ceil(root.height / root.shrink) + 2 * root.spare
        scale: root.shrink
        transformOrigin: Item.TopLeft
        // (kept as a picture, so it is blurred once, not at every key press)
        layer.enabled: true
        layer.smooth: true
        opacity: root.ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }

        Image {
            id: image
            anchors.fill: parent
            source: root.source
            sourceSize: Qt.size(width, height)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }

        MultiEffect {
            anchors.fill: parent
            source: image
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 1
            blurMax: 20
        }

        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: 1 - Math.min(root.brightness, 0.3 / Math.max(0.01, root.brightest))
        }
    }
}
