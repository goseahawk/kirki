import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import qs.common
import qs.services

// Sound: the speakers, microphones and apps, each with its volume. Click a
// device to use it.
PanelPopup {
    id: root

    popupName: "volume"
    popupWidth: 380
    popupHeight: Math.min(600, col.implicitHeight + 32)
    radius: Theme.hugeRadius

    Flickable {
        anchors.fill: parent
        anchors.margins: 16
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: col
            width: parent.width
            spacing: 8

            PopupHeader {
                title: "Sound"

                RoundButton {
                    icon: "settings"
                    tooltip: "Sound Settings"
                    onClicked: { Ui.close(); Ui.openSettings("sound"); }
                }
            }

            SectionTitle { text: "Playback"; visible: Audio.sinks.length > 0 }

            Repeater {
                model: ScriptModel { values: Audio.sinks }
                VolumeCard {
                    required property var modelData
                    node: modelData
                    chosen: modelData === Audio.sink
                    onChoose: Pipewire.preferredDefaultAudioSink = modelData
                }
            }

            SectionTitle { text: "Recording"; visible: Audio.sources.length > 0 }

            Repeater {
                model: ScriptModel { values: Audio.sources }
                VolumeCard {
                    required property var modelData
                    node: modelData
                    mic: true
                    chosen: modelData === Audio.source
                    onChoose: Pipewire.preferredDefaultAudioSource = modelData
                }
            }

            SectionTitle { text: "Apps"; visible: Audio.streams.length > 0 }

            Repeater {
                model: ScriptModel { values: Audio.streams }
                VolumeCard {
                    required property var modelData
                    node: modelData
                    stream: true
                }
            }

            KText {
                visible: !Audio.ready
                text: "No sound devices found"
                color: Theme.textMuted
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 12
                Layout.bottomMargin: 12
            }
        }
    }

    component SectionTitle: KText {
        color: Theme.textMuted
        font.pointSize: Theme.smallFontSize
        font.weight: Font.DemiBold
        Layout.topMargin: 4
        Layout.leftMargin: 4
    }

    // A device (chosen or not) or an app, with its volume
    component VolumeCard: Rectangle {
        id: row

        property var node: null
        property bool mic: false
        property bool stream: false
        property bool chosen: false
        readonly property var audio: node ? node.audio : null
        readonly property real volume: audio ? audio.volume : 0
        readonly property bool muted: audio ? audio.muted : false

        signal choose

        Layout.fillWidth: true
        implicitHeight: 74
        radius: Theme.cardRadius
        color: Theme.alpha(Theme.text, cardMouse.containsMouse && !chosen ? 0.1 : 0.055)
        Behavior on color { ColorAnimation { duration: Theme.shortAnim } }

        MouseArea {
            id: cardMouse
            anchors.fill: parent
            enabled: !row.stream
            hoverEnabled: true
            onClicked: row.choose()
        }

        Rectangle {
            x: 14
            y: 13
            width: 16
            height: 16
            radius: 8
            visible: !row.stream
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
            x: 13
            y: 12
            visible: row.stream
            name: row.stream ? Audio.streamIcon(row.node) : ""
            appIcon: row.stream
            instead: "music"
            size: 18
        }

        KText {
            x: 40
            y: 21 - height / 2
            width: parent.width - x - 14
            text: row.stream ? Audio.streamName(row.node) : Audio.nameOf(row.node)
            font.weight: row.chosen ? Font.DemiBold : Font.Normal
        }

        IconButton {
            x: 22 - width / 2
            y: 50 - height / 2
            icon: row.mic ? Audio.micIcon(row.volume, row.muted) : Audio.volumeIcon(row.volume, row.muted)
            iconSize: 18
            tooltip: row.muted ? "Unmute" : "Mute"
            onClicked: if (row.audio) row.audio.muted = !row.audio.muted
        }

        KSlider {
            x: 40
            y: 50 - height / 2
            width: percent.x - x - 6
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
            x: parent.width - width - 14
            y: 50 - height / 2
            width: 40
            text: row.muted ? "Muted" : Math.round(row.volume * 100) + "%"
            horizontalAlignment: Text.AlignRight
            color: Theme.textMuted
            font.features: { "tnum": 1 }
        }
    }
}
