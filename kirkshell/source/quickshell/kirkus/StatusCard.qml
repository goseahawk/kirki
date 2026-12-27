import QtQuick
import QtQuick.Layouts
import qs.common

// How it stands: up to date, a new version ready, an update running or finished... What it says is Backend.card
// in backend.py; the icons and colors are here.
Rectangle {
    id: root

    property var card: ({})
    // Its button can't be clicked now
    property bool waiting: false
    // The update's output is shown under the card
    property bool detailed: false

    signal clicked(var button)
    signal showNews
    signal showDetails

    // name -> its icon, its color, and the color round it
    readonly property var looks: ({
        "current": ["check", Theme.positive, Theme.positive],
        "done": ["check", Theme.positive, Theme.positive],
        "ready": ["arrow-down", Theme.accentWords, Theme.accent],
        "arch": ["arrow-down", Theme.accentWords, Theme.accent],
        "skipped": ["info", Theme.textMuted, Theme.textMuted],
        "checking": ["refresh-cw", Theme.accentWords, Theme.accent],
        "running": ["refresh-cw", Theme.accentWords, Theme.accent],
        "restart": ["rotate-cw", Theme.accentWords, Theme.accent],
        "failed": ["triangle-alert", Theme.negative, Theme.negative],
        "offline": ["wifi-off", Theme.neutral, Theme.neutral]
    })
    readonly property var look: looks[card.name] || looks.skipped
    readonly property bool hasProgress: card.progress !== undefined

    Layout.fillWidth: true
    implicitWidth: 400
    implicitHeight: column.implicitHeight + 40
    radius: Theme.cardRadius
    color: Theme.card
    border.width: 1
    border.color: Theme.edge

    Rectangle {
        id: badge
        x: 20
        y: 20
        width: 44
        height: 44
        radius: 22
        color: Theme.alpha(root.look[2], 0.2)

        LineIcon {
            id: badgeIcon
            anchors.centerIn: parent
            name: root.look[0]
            color: root.look[1]
            size: 22

            RotationAnimator on rotation {
                running: root.card.name === "checking" && Theme.animationFactor > 0
                from: 0
                to: 360
                duration: 1600
                loops: Animation.Infinite
                onRunningChanged: if (!running) badgeIcon.rotation = 0
            }
        }
    }

    ColumnLayout {
        id: column
        anchors.left: badge.right
        anchors.leftMargin: 16
        anchors.right: parent.right
        anchors.rightMargin: 20
        y: 20
        spacing: 3

        KText {
            Layout.fillWidth: true
            Layout.minimumHeight: root.card.body ? 0 : badge.height
            text: root.card.heading || ""
            font.pointSize: Theme.fontSize + 3
            font.weight: Font.DemiBold
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
        }
        KText {
            Layout.fillWidth: true
            visible: text !== ""
            text: root.card.body || ""
            color: Theme.textMuted
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
        }

        // How far it is: a bar that fills, or a piece that goes along it when there's no telling
        Rectangle {
            id: bar
            Layout.fillWidth: true
            Layout.topMargin: 12
            visible: root.hasProgress
            implicitHeight: 6
            radius: 3
            color: Theme.alpha(Theme.text, 0.12)
            clip: true

            Rectangle {
                readonly property bool known: root.hasProgress && root.card.progress >= 0
                property real along: 0

                x: known ? 0 : along * (bar.width + width) - width
                width: known ? Math.max(6, bar.width * root.card.progress) : bar.width * 0.3
                height: parent.height
                radius: 3
                color: Theme.accent

                Behavior on width { NumberAnimation { duration: Theme.longAnim } }
                NumberAnimation on along {
                    running: root.hasProgress && root.card.progress < 0
                    from: 0
                    to: 1
                    duration: 1800
                    loops: Animation.Infinite
                }
            }
        }
        KText {
            Layout.fillWidth: true
            Layout.topMargin: 3
            visible: root.hasProgress && text !== ""
            text: root.card.line || ""
            color: Theme.textMuted
            font.pointSize: Theme.smallFontSize
        }

        Flow {
            Layout.fillWidth: true
            Layout.topMargin: 11
            visible: !!(root.card.button || root.card.whatsNew || root.card.details)
            spacing: 8

            KButton {
                visible: !!root.card.button
                text: root.card.button ? root.card.button.text : ""
                primary: !!root.card.button && root.card.button.primary
                enabled: !root.waiting
                onClicked: if (enabled) root.clicked(root.card.button)
            }
            KButton {
                visible: !!root.card.whatsNew
                text: "What's New"
                onClicked: root.showNews()
            }
            KButton {
                visible: !!root.card.details
                text: root.detailed ? "Hide Details" : "Show Details"
                onClicked: root.showDetails()
            }
        }
    }
}
