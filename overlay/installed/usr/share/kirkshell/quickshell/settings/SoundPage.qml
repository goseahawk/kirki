import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.common
import qs.services

// Speakers, headphones and microphones (PipeWire): which one is used, how
// loud, and each sound card's profile; and how loud apps play.
SettingsPage {
    id: page

    title: "Sound"
    description: "Where sound plays and records, and how loud. The volume keys change the playback device that is chosen."

    // Sound cards with more than one profile, from pw-dump:
    // [{ id, name, current, options: [{ value, text }] }]
    property var cards: []

    onShown: refreshCards()
    readonly property int deviceCount: Audio.sinks.length + Audio.sources.length
    onDeviceCountChanged: if (visible) refreshLater.restart()

    function refreshCards() {
        cardDump.running = false;
        cardDump.running = true;
    }

    function readCards(text) {
        let objects;
        try {
            objects = JSON.parse(text);
        } catch (e) {
            return;
        }
        const list = [];
        for (const o of objects || []) {
            if (o.type !== "PipeWire:Interface:Device" || !o.info || !o.info.props) continue;
            const props = o.info.props;
            if (props["media.class"] !== "Audio/Device") continue;
            const params = o.info.params || {};
            const now = (params.Profile || [])[0];
            const current = now && now.index !== undefined ? now.index : -1;
            const options = (params.EnumProfile || [])
                .filter(p => p.index !== undefined && (p.available !== "no" || p.index === current))
                .map(p => ({ value: p.index, text: p.description || p.name || ("Profile " + p.index) }));
            if (options.length < 2) continue;
            list.push({
                id: o.id,
                name: props["device.description"] || props["device.nick"] || props["device.name"] || ("Card " + o.id),
                current: current,
                options: options
            });
        }
        list.sort((a, b) => a.name.localeCompare(b.name));
        cards = list;
    }

    function setProfile(card, index) {
        Quickshell.execDetached(["wpctl", "set-profile", String(card.id), String(index)]);
        refreshLater.restart();
    }

    Process {
        id: cardDump
        command: ["pw-dump"]
        stdout: StdioCollector {
            onStreamFinished: page.readCards(text)
        }
    }

    Timer {
        id: refreshLater
        interval: 700
        onTriggered: page.refreshCards()
    }

    Note {
        Layout.leftMargin: 4
        visible: !Audio.ready
        color: Theme.negative
        font.pointSize: Theme.fontSize
        text: "No sound devices found. Is PipeWire running?"
    }

    // ---- Playback
    Section {
        visible: Audio.sinks.length > 0
        title: "Playback"
        note: "Click a device to play sound there."

        ListBox {
            id: sinkList
            Repeater {
                model: ScriptModel { values: Audio.sinks }
                VolumeRow {
                    required property var modelData
                    required property int index
                    width: sinkList.rowWidth
                    node: modelData
                    first: index === 0
                    chosen: modelData === Audio.sink
                    onChoose: Pipewire.preferredDefaultAudioSink = modelData
                }
            }
        }
    }

    // ---- Recording
    Section {
        visible: Audio.sources.length > 0
        title: "Recording"
        note: "Click a microphone to record from it. The bar under it moves when it hears you."

        ListBox {
            id: sourceList
            Repeater {
                model: ScriptModel { values: Audio.sources }
                VolumeRow {
                    required property var modelData
                    required property int index
                    width: sourceList.rowWidth
                    node: modelData
                    mic: true
                    first: index === 0
                    chosen: modelData === Audio.source
                    onChoose: Pipewire.preferredDefaultAudioSource = modelData
                }
            }
        }
    }

    // ---- Apps
    Section {
        visible: Audio.ready
        title: "Apps"
        note: Audio.streams.length > 0 ? "How loud each app plays, on top of the device's volume." : "Apps playing sound show up here."

        ListBox {
            id: streamList
            visible: Audio.streams.length > 0
            Repeater {
                model: ScriptModel { values: Audio.streams }
                VolumeRow {
                    required property var modelData
                    required property int index
                    width: streamList.rowWidth
                    node: modelData
                    stream: true
                    first: index === 0
                }
            }
        }
    }

    // ---- Sound cards
    Section {
        visible: page.cards.length > 0
        title: "Sound cards"
        note: "A card's profile picks its outputs and inputs, such as HDMI or headphones, or a headset's microphone."

        Card {
            Repeater {
                model: page.cards

                ChoiceRow {
                    required property var modelData

                    title: modelData.name
                    popupLayer: page.popupLayer
                    value: modelData.current
                    options: modelData.options
                    onActivated: v => {
                        if (v !== modelData.current) page.setProfile(modelData, v);
                    }
                }
            }
        }
    }

    // A device or app: chosen or not, its name, mute and volume, and for a
    // microphone how loud it hears
    component VolumeRow: Item {
        id: row

        property var node: null
        property bool mic: false
        property bool stream: false
        property bool chosen: false
        property bool first: false
        readonly property var audio: node ? node.audio : null
        readonly property real volume: audio ? audio.volume : 0
        readonly property bool muted: audio ? audio.muted : false

        signal choose

        height: 66

        RowLine { first: row.first }

        HoverRect {
            anchors.fill: parent
            anchors.margins: 2
            visible: !row.stream
            hovered: chooseMouse.containsMouse && !row.chosen
        }

        MouseArea {
            id: chooseMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: !row.stream
            onClicked: row.choose()
        }

        // the dot that shows the chosen device
        Rectangle {
            id: dot
            visible: !row.stream
            anchors.left: parent.left
            anchors.leftMargin: 12
            y: 14
            width: 16
            height: 16
            radius: 8
            color: "transparent"
            border.width: 2
            border.color: row.chosen ? Theme.accent : Theme.alpha(Theme.text, 0.4)

            Rectangle {
                anchors.centerIn: parent
                width: 8
                height: 8
                radius: 4
                color: Theme.accent
                visible: row.chosen
            }
        }

        EntryIcon {
            id: appIcon
            visible: row.stream
            anchors.left: parent.left
            anchors.leftMargin: 12
            y: 12
            name: row.stream ? Audio.streamIcon(row.node) : ""
            appIcon: row.stream
            instead: "music"
            size: 20
        }

        KText {
            anchors.left: parent.left
            anchors.leftMargin: 40
            anchors.right: parent.right
            anchors.rightMargin: 12
            y: 12
            text: row.stream ? Audio.streamName(row.node) : Audio.nameOf(row.node)
            font.weight: row.chosen ? Font.DemiBold : Font.Normal
        }

        IconButton {
            id: muteButton
            anchors.left: parent.left
            anchors.leftMargin: 34
            y: 34
            icon: row.mic ? Audio.micIcon(row.volume, row.muted) : Audio.volumeIcon(row.volume, row.muted)
            iconSize: 18
            tooltip: row.muted ? "Unmute" : "Mute"
            onClicked: if (row.audio) row.audio.muted = !row.audio.muted
        }

        KSlider {
            id: slider
            anchors.left: muteButton.right
            anchors.leftMargin: 6
            anchors.right: percent.left
            anchors.rightMargin: 10
            anchors.verticalCenter: muteButton.verticalCenter
            wheelMoves: false
            value: row.volume
            muted: row.muted
            to: 1.0
            step: 0.01
            onMoved: v => {
                if (!row.audio) return;
                row.audio.muted = false;
                row.audio.volume = v;
            }
        }

        KText {
            id: percent
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: muteButton.verticalCenter
            width: 40
            horizontalAlignment: Text.AlignRight
            text: Math.round(row.volume * 100) + "%"
            color: row.muted ? Theme.textMuted : Theme.text
        }

        // how loud the microphone hears, while the page is open
        PwNodePeakMonitor {
            id: peaks
            node: row.mic ? row.node : null
            enabled: row.mic && page.visible
        }
        Rectangle {
            visible: row.mic
            anchors.left: slider.left
            anchors.right: slider.right
            anchors.top: slider.bottom
            anchors.topMargin: 3
            height: 3
            radius: 1.5
            color: Theme.alpha(Theme.text, 0.1)

            Rectangle {
                width: parent.width * Math.min(1, peaks.peak)
                height: parent.height
                radius: parent.radius
                color: row.muted ? Theme.textMuted : Theme.positive
            }
        }
    }
}
