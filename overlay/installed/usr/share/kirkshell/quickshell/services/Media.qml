pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// Music and video players (MPRIS), for the media controls
Singleton {
    id: root

    readonly property var players: Mpris.players.values.filter(p => p.canControl !== false)
    // The one picked in the pop-up (until another starts to play), else the
    // player that is playing, else the one used most recently
    property var picked: null
    property var chosen: null
    readonly property var player: {
        const list = players;
        if (list.length === 0) return null;
        if (picked && list.includes(picked)) return picked;
        const playing = list.find(p => p.isPlaying);
        if (playing) return playing;
        if (chosen && list.includes(chosen)) return chosen;
        return list[list.length - 1];
    }
    readonly property bool active: player !== null
    readonly property bool playing: player !== null && player.isPlaying

    onPlayerChanged: if (player) chosen = player

    function pick(p) {
        picked = p;
    }

    Instantiator {
        model: ScriptModel { values: root.players }

        QtObject {
            required property var modelData
            readonly property bool playing: modelData.isPlaying
            onPlayingChanged: if (playing && root.picked !== modelData) root.picked = null
        }
    }

    function title(p) {
        if (!p) return "";
        return p.trackTitle || p.identity || "Unknown";
    }

    function artist(p) {
        if (!p) return "";
        const a = p.trackArtist;
        if (Array.isArray(a)) return a.join(", ");
        return a || "";
    }

    function playPause() {
        if (player && player.canTogglePlaying) player.togglePlaying();
    }

    function next() {
        if (player && player.canGoNext) player.next();
    }

    function previous() {
        if (player && player.canGoPrevious) player.previous();
    }

    function stop() {
        if (player && player.canControl) player.stop();
    }
}
