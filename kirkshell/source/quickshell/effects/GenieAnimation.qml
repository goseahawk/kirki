import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// One window going into its icon on the panel (minimize) or coming back out of
// it (restore), drawn from a picture of the window (shaders/genie.vert).
//
// Minimize: take a still of the screen; show the window's part of it exactly
// over the window; tell Hyprland the window can go; then bend it into the icon.
// Restore: the picture taken then comes out of the icon to where the window
// will be; then Hyprland brings the window back under it, and it goes.
Item {
    id: root

    required property var anim

    readonly property bool minimizing: anim.kind === "minimize"
    readonly property rect box: anim.box
    readonly property string bareAddress: anim.address.replace(/^0x/, "")

    // 0: the window where it is; 1: squeezed into its icon
    property real progress: minimizing ? 0 : 1
    // minimize: capture, cover, going, animate, picture, done
    // restore: load, animate, cover, coming, shown, done
    property string phase: minimizing ? "capture" : "load"
    property int frames: 0
    property bool told: false
    property var picture: null
    property bool grabbing: false

    readonly property bool ready: minimizing ? copy.hasContent : image.status === Image.Ready

    function setPhase(name) {
        phase = name;
        frames = 0;
        switch (name) {
        case "cover": timeout.startIn(150); break;
        case "going": timeout.startIn(200); break;
        case "coming": timeout.startIn(300); break;
        case "shown": timeout.startIn(80); break;
        case "picture": timeout.startIn(400); break;
        case "animate":
            timeout.stop();
            motion.from = minimizing ? 0 : 1;
            motion.to = minimizing ? 1 : 0;
            motion.restart();
            break;
        default: timeout.stop();
        }
    }

    // Move on to the next step: "late" when a step took too long
    function advance(late) {
        switch (phase) {
        case "capture":
        case "load":
            // no picture: the window goes (or comes back) without the animation
            if (late || !ready) { done(); return; }
            setPhase(minimizing ? "cover" : "animate");
            break;
        case "cover":
            if (minimizing) {
                grabbing = true;
                const dpr = anim.screen.devicePixelRatio || 1;
                still.grabToImage(result => {
                    root.picture = result;
                    root.grabbing = false;
                    if (root.phase === "picture") root.done();
                }, Qt.size(Math.ceil(box.width * dpr), Math.ceil(box.height * dpr)));
            }
            told = true;
            MinimizeAnimation.tellHyprland(anim, true);
            setPhase(minimizing ? "going" : "coming");
            break;
        case "going":
            setPhase("animate");
            break;
        case "coming":
            setPhase("shown");
            break;
        case "animate":
            if (minimizing) {
                if (grabbing) setPhase("picture");
                else done();
            } else {
                setPhase("cover");
            }
            break;
        case "shown":
        case "picture":
            done();
            break;
        }
    }

    function done() {
        if (phase === "done") return;
        if (!told) {
            told = true;
            MinimizeAnimation.tellHyprland(anim, false);
        }
        phase = "done";
        timeout.stop();
        motion.stop();
        MinimizeAnimation.finish(anim, picture);
    }

    function onReadyNow() {
        if (ready && (phase === "capture" || phase === "load")) advance(false);
    }
    onReadyChanged: onReadyNow()
    Component.onCompleted: {
        // the picture can already be there (and the next step started)
        if (phase !== "capture" && phase !== "load") return;
        timeout.startIn(minimizing ? 600 : 300);
        onReadyNow();
    }

    Timer {
        id: timeout
        function startIn(ms) {
            interval = ms;
            restart();
        }
        onTriggered: root.advance(true)
    }

    // whatever happens, not for ever
    Timer {
        interval: 4000
        running: true
        onTriggered: root.done()
    }

    NumberAnimation {
        id: motion
        target: root
        property: "progress"
        duration: root.minimizing ? 420 : 380
        easing.type: Easing.InOutSine
        onFinished: if (root.phase === "animate") root.advance(false)
    }

    // The picture has to be on screen before the window goes: count the
    // frames shown (asking for one more if need be)
    Connections {
        target: root.Window.window
        function onFrameSwapped() {
            if (root.phase !== "cover") return;
            root.frames++;
            if (root.frames >= 2) root.advance(false);
            else root.Window.window.update();
        }
    }

    Connections {
        target: MinimizeAnimation
        function onWindowMoved(address, workspace) {
            if (address !== root.bareAddress) return;
            if (root.phase === "going" || root.phase === "coming") root.advance(false);
        }
        function onWindowClosed(address) {
            if (address !== root.bareAddress) return;
            root.told = true;
            root.picture = null;
            root.done();
        }
    }

    // Minimize: a still of the screen, cut to the window
    Item {
        id: still
        x: root.box.x
        y: root.box.y
        width: root.box.width
        height: root.box.height
        clip: true

        ScreencopyView {
            id: copy
            x: -root.box.x
            y: -root.box.y
            width: root.anim.screen.width
            height: root.anim.screen.height
            captureSource: root.minimizing ? root.anim.screen : null
        }
    }

    // Restore: the picture taken when it was minimized
    Image {
        id: image
        x: root.box.x
        y: root.box.y
        width: root.box.width
        height: root.box.height
        source: !root.minimizing && root.anim.picture ? root.anim.picture.url : ""
        asynchronous: false
        cache: false
        smooth: true
    }

    ShaderEffect {
        anchors.fill: parent
        visible: root.ready && root.phase !== "capture" && root.phase !== "load" && root.phase !== "done"

        property variant source: ShaderEffectSource {
            sourceItem: root.minimizing ? still : image
            hideSource: true
            mipmap: true
        }
        property real progress: root.progress
        property real radius: root.anim.radius
        property vector4d from: Qt.vector4d(root.box.x, root.box.y, root.box.width, root.box.height)
        property vector4d to: Qt.vector4d(root.anim.target.x, root.anim.target.y, root.anim.target.width, root.anim.target.height)

        mesh: GridMesh {
            resolution: Qt.size(12, 48)
        }
        vertexShader: Qt.resolvedUrl("shaders/genie.vert.qsb")
        fragmentShader: Qt.resolvedUrl("shaders/genie.frag.qsb")
    }
}
