pragma Singleton

import QtQuick
import Quickshell
import qs.common

// The on-screen display shown when volume or brightness changes
Singleton {
    id: root

    property bool visible: false
    property string icon: ""
    property real value: 0      // 0..1 (volume may go a little above 1)
    property bool muted: false
    property string label: ""
    property var screen: null

    function show(kind, value, muted) {
        let icon = "";
        if (kind === "volume") icon = Audio.volumeIcon(value, muted);
        else if (kind === "mic") icon = Audio.micIcon(value, muted);
        else if (kind === "brightness") icon = "sun";
        else if (kind === "keyboard") icon = "keyboard-light";
        root.icon = icon;
        root.value = Math.max(0, value);
        root.muted = !!muted;
        root.label = muted ? "Muted" : Math.round(root.value * 100) + "%";
        root.screen = Ui.focusedScreen();
        root.visible = true;
        hideTimer.restart();
    }

    function showVolume() {
        // Wait a moment for PipeWire to report the new volume
        volumeLater.kind = "volume";
        volumeLater.restart();
    }

    function showMic() {
        volumeLater.kind = "mic";
        volumeLater.restart();
    }

    Timer {
        id: volumeLater
        property string kind: "volume"
        interval: 60
        onTriggered: {
            if (kind === "mic") root.show("mic", Audio.micVolume, Audio.micMuted);
            else root.show("volume", Audio.volume, Audio.muted);
        }
    }

    Timer {
        id: hideTimer
        interval: 1800
        onTriggered: root.visible = false
    }
}
