import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Widgets
import qs.common
import qs.services
import "../services/words.js" as Words

// One notification. As a pop-up: its app's icon in a tile, the app's name,
// the title, text, picture and buttons. In the list under the clock
// (`inHistory`) it is smaller, with the time at its right end, where the
// close button shows while the mouse is on it.
//
// Everything is placed by hand (no layouts): the list of pop-ups moves the
// others out of the way as one is added, so it needs its height right away.
Item {
    id: root

    required property var entry
    property bool inHistory: false
    readonly property var n: entry ? entry.notification : null
    readonly property bool critical: n !== null && n.urgency === NotificationUrgency.Critical
    readonly property var actions: n ? n.actions.filter(a => a.identifier !== "default") : []

    // An icon or a file sent as the picture (what notify-send's -i does)
    readonly property string imageName: n && n.image && n.image.startsWith("image://icon/") ? n.image.slice(13).split("?")[0] : ""
    readonly property string appIcon: {
        if (!n) return "";
        if (n.appIcon) return n.appIcon;
        const e = n.desktopEntry ? DesktopEntries.heuristicLookup(n.desktopEntry) : null;
        if (e && e.icon) return e.icon;
        if (imageName !== "" && !imageName.startsWith("/")) return imageName;
        const byName = n.appName ? DesktopEntries.heuristicLookup(n.appName) : null;
        return byName ? byName.icon : "";
    }
    // (who wrote, in a chat; a screenshot)
    readonly property string picture: {
        if (!n || !n.image || (imageName !== "" && imageName === appIcon)) return "";
        if (imageName.startsWith("/")) return "file://" + imageName;
        // (an icon the icon theme doesn't have)
        if (imageName !== "" && Quickshell.iconPath(imageName, true) === "") return "";
        return n.image;
    }
    readonly property bool hasPicture: picture !== "" && image.status !== Image.Error
    readonly property bool hovered: hover.hovered

    readonly property int pad: inHistory ? 12 : 16
    readonly property int pictureSize: inHistory ? 40 : 52
    readonly property int wordsX: pad + tile.width + (inHistory ? 10 : 12)
    readonly property int wordsY: pad + (inHistory ? 0 : 20)
    readonly property real wordsWidth: width - wordsX - pad - (inHistory ? when.width + 8 : 0)
    readonly property real textWidth: wordsWidth - (hasPicture ? pictureSize + 12 : 0)
    readonly property real textHeight: title.implicitHeight + (body.visible ? body.implicitHeight + 1 : 0)
    readonly property real buttonsY: wordsY + Math.max(textHeight, hasPicture ? pictureSize : 0) + 10

    implicitHeight: Math.ceil(Math.max(pad + tile.height, buttons.visible ? buttonsY + Math.max(30, buttons.implicitHeight) : buttonsY - 10) + pad)

    onHoveredChanged: if (entry && !inHistory) entry.hovered = hovered

    HoverHandler {
        id: hover
    }

    Rectangle {
        visible: root.inHistory
        anchors.fill: parent
        radius: 14
        color: Theme.alpha(Theme.text, root.hovered ? 0.1 : 0.06)
        Behavior on color { ColorAnimation { duration: Theme.shortAnim } }
    }

    // Urgent ones have a red outline
    Rectangle {
        visible: root.critical
        anchors.fill: parent
        radius: root.inHistory ? 14 : 18
        color: "transparent"
        border.width: 1
        border.color: Theme.alpha(Theme.negative, 0.7)
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: m => {
            if (m.button === Qt.MiddleButton) Notifs.dismiss(root.entry);
            else Notifs.activate(root.entry);
        }
    }

    // The app's icon
    Rectangle {
        id: tile
        x: root.pad
        y: root.pad
        width: root.inHistory ? 28 : 40
        height: width
        radius: 11
        color: root.inHistory ? "transparent" : root.critical ? Theme.alpha(Theme.negative, 0.2) : Theme.alpha(Theme.text, 0.08)

        EntryIcon {
            anchors.centerIn: parent
            readonly property string sign: Icons.sign(root.appIcon)
            name: sign || root.appIcon
            appIcon: sign === ""
            instead: "bell"
            size: sign !== "" ? 22 : 28
            color: root.critical ? Theme.negative : Theme.text
        }
    }

    // A pop-up's first line: the app's name, the time and the close button
    KText {
        visible: !root.inHistory
        x: root.wordsX
        y: root.pad
        width: root.wordsWidth - 28
        height: 18
        text: root.n ? (root.n.appName || "Notification") + "  ·  " + Notifs.timeText(root.entry.time) : ""
        color: Theme.textMuted
        font.pointSize: Theme.smallFontSize
    }
    RoundButton {
        visible: !root.inHistory
        anchors.right: parent.right
        anchors.rightMargin: root.pad - 2
        y: root.pad - 2
        size: 22
        iconSize: 16
        icon: "x"
        onClicked: Notifs.hidePopup(root.entry)
    }

    KText {
        id: title
        x: root.wordsX
        y: root.wordsY
        width: root.textWidth
        text: root.n ? root.n.summary : ""
        font.pointSize: Theme.fontSize + (root.inHistory ? 0 : 0.5)
        font.weight: Font.DemiBold
        wrapMode: Text.Wrap
        maximumLineCount: 2
    }

    KText {
        id: body
        visible: text !== ""
        x: root.wordsX
        y: root.wordsY + title.implicitHeight + 1
        width: root.textWidth
        text: root.n ? Words.notification(root.n.body) : ""
        textFormat: Text.StyledText
        font.pointSize: root.inHistory ? Theme.smallFontSize : Theme.fontSize
        wrapMode: Text.Wrap
        maximumLineCount: root.inHistory ? 4 : 6
        color: Theme.mix(Theme.text, Theme.window, 0.15)
        linkColor: Theme.accentWords
        onLinkActivated: link => Qt.openUrlExternally(link)
    }

    ClippingRectangle {
        visible: root.hasPicture
        x: root.wordsX + root.textWidth + 12
        y: root.wordsY + 2
        width: root.pictureSize
        height: root.pictureSize
        radius: Theme.radius
        color: "transparent"

        Image {
            id: image
            anchors.fill: parent
            source: root.picture
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(160, 160)
            asynchronous: true
        }
    }

    // Its buttons
    Flow {
        id: buttons
        visible: root.actions.length > 0
        x: root.wordsX
        y: root.buttonsY
        width: root.wordsWidth
        spacing: 8

        Repeater {
            model: root.actions

            PillButton {
                required property var modelData
                checked: true
                weight: Font.Medium
                text: modelData.text
                onClicked: {
                    modelData.invoke();
                    if (root.n && !root.n.resident) root.n.dismiss();
                }
            }
        }
    }

    // In the list: when it came, and the close button in its place
    Item {
        id: when
        visible: root.inHistory
        anchors.right: parent.right
        anchors.rightMargin: root.pad
        y: root.pad
        width: Math.max(22, Math.ceil(time.implicitWidth))
        height: 18

        KText {
            id: time
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.hovered
            text: root.entry ? Notifs.timeText(root.entry.time) : ""
            color: Theme.textMuted
            font.pointSize: Theme.smallFontSize
        }
        RoundButton {
            anchors.right: parent.right
            anchors.rightMargin: -3
            anchors.verticalCenter: parent.verticalCenter
            visible: root.hovered
            size: 22
            iconSize: 16
            icon: "x"
            onClicked: Notifs.dismiss(root.entry)
        }
    }
}
