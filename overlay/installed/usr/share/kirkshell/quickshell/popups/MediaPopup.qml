import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.common
import qs.services

// What is playing: its cover, title and artist, how far it is, and the
// buttons. With more than one player open, choose one at the top.
PanelPopup {
    id: root

    popupName: "media"
    popupWidth: 320
    popupHeight: player !== null ? col.implicitHeight + 40 : 100
    radius: Theme.hugeRadius

    readonly property var player: Media.player

    // Position updates while open
    Timer {
        interval: 1000
        repeat: true
        running: root.shown && root.player !== null && root.player.isPlaying
        onTriggered: if (root.player) root.player.positionChanged()
    }

    function time(secs) {
        if (!(secs > 0)) return "0:00";
        const s = Math.floor(secs % 60);
        const m = Math.floor(secs / 60) % 60;
        const h = Math.floor(secs / 3600);
        return (h > 0 ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(s).padStart(2, "0");
    }

    ColumnLayout {
        id: col
        x: 20
        y: 20
        width: parent.width - 40
        spacing: 14
        visible: root.player !== null

        Flow {
            visible: Media.players.length > 1
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: ScriptModel { values: Media.players }
                PillButton {
                    required property var modelData
                    text: modelData.identity
                    checked: modelData === root.player
                    onClicked: Media.pick(modelData)
                }
            }
        }

        ClippingRectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 240
            implicitHeight: 240
            radius: Theme.bigRadius
            color: Theme.alpha(Theme.text, 0.06)

            Image {
                id: art
                anchors.fill: parent
                source: root.player ? root.player.trackArtUrl : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize: Qt.size(480, 480)
            }

            LineIcon {
                anchors.centerIn: parent
                visible: art.status !== Image.Ready
                name: "music"
                size: 80
                color: Theme.mix(Theme.text, Theme.window, 0.6)
            }
        }

        ColumnLayout {
            spacing: 2
            Layout.fillWidth: true

            KText {
                text: Media.title(root.player)
                font.pointSize: Theme.fontSize + 2
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
                Layout.fillWidth: true
            }
            KText {
                text: Media.artist(root.player) || (root.player ? root.player.identity : "")
                color: Theme.textMuted
                horizontalAlignment: Text.AlignHCenter
                Layout.fillWidth: true
            }
        }

        ColumnLayout {
            visible: root.player !== null && root.player.lengthSupported && root.player.length > 0
            Layout.fillWidth: true
            spacing: 0

            KSlider {
                Layout.fillWidth: true
                from: 0
                to: root.player && root.player.length > 0 ? root.player.length : 1
                step: 0
                enabled: root.player !== null && root.player.canSeek
                value: root.player ? root.player.position : 0
                onMoved: v => { if (root.player && root.player.canSeek) root.player.position = v; }
            }
            RowLayout {
                Layout.fillWidth: true

                Time { text: root.time(root.player ? root.player.position : 0) }
                Item { Layout.fillWidth: true }
                Time { text: root.time(root.player ? root.player.length : 0) }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 14

            RoundButton {
                size: 44
                iconSize: 22
                icon: "skip-back-filled"
                tooltip: "Previous"
                enabled: root.player !== null && root.player.canGoPrevious
                onClicked: Media.previous()
            }

            Rectangle {
                implicitWidth: 56
                implicitHeight: 56
                radius: 28
                color: playMouse.pressed ? Theme.accentFillPressed : playMouse.containsMouse ? Theme.accentFillHover : Theme.accentFill
                Behavior on color { ColorAnimation { duration: Theme.shortAnim } }

                LineIcon {
                    anchors.centerIn: parent
                    size: 28
                    name: Media.playing ? "pause-filled" : "play-filled"
                    color: Theme.accentText
                }
                MouseArea {
                    id: playMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: Media.playPause()
                }
            }

            RoundButton {
                size: 44
                iconSize: 22
                icon: "skip-forward-filled"
                tooltip: "Next"
                enabled: root.player !== null && root.player.canGoNext
                onClicked: Media.next()
            }
        }
    }

    KText {
        anchors.centerIn: parent
        visible: root.player === null
        text: "Nothing is playing"
        color: Theme.textMuted
    }

    component Time: KText {
        color: Theme.textMuted
        font.pointSize: Theme.smallFontSize
        font.features: { "tnum": 1 }
    }
}
