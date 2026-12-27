import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// Notification pop-ups, in the corner chosen in Kirkshell Settings (the
// bottom-right one, above the panel, at first), in line with the panel's
// end. The newest is nearest the corner; hover one to keep it open.
PanelWindow {
    id: root

    readonly property string position: Settings.notificationPosition
    readonly property bool atTop: position.startsWith("top")
    readonly property bool atLeft: position.endsWith("left")
    // (room for the shadow on the inner sides)
    readonly property int pad: 18
    readonly property int edge: 8

    screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    visible: Notifs.popups.length > 0 && !Session.locked && !Ui.logoutVisible
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kirkshell-notifications"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: root.atTop
        bottom: !root.atTop
        left: root.atLeft
        right: !root.atLeft
    }

    readonly property int cardWidth: 380
    implicitWidth: cardWidth + pad + edge
    implicitHeight: Math.min(list.contentHeight + pad + edge, screen ? screen.height * 0.8 : 800)

    // (the shadows let clicks through)
    mask: Region { item: area }

    Item {
        id: area
        x: list.x
        width: list.width
        y: root.atTop ? list.y : list.y + list.height - height
        height: Math.min(list.height, list.contentHeight)
    }

    ListView {
        id: list
        anchors.fill: parent
        anchors.leftMargin: root.atLeft ? root.edge : root.pad
        anchors.rightMargin: root.atLeft ? root.pad : root.edge
        anchors.topMargin: root.atTop ? root.edge : root.pad
        anchors.bottomMargin: root.atTop ? root.pad : root.edge
        spacing: 10
        interactive: false
        verticalLayoutDirection: root.atTop ? ListView.TopToBottom : ListView.BottomToTop

        model: ScriptModel {
            values: Notifs.popups
        }

        delegate: Item {
            id: toast
            required property var modelData
            width: root.cardWidth
            height: card.implicitHeight

            Frame {
                anchors.fill: parent
                radius: 18
                color: Theme.glassSurface
            }

            NotificationCard {
                id: card
                anchors.fill: parent
                entry: toast.modelData
            }
        }

        add: Transition {
            NumberAnimation { property: "x"; from: root.atLeft ? -80 : 80; to: 0; duration: Theme.longAnim; easing.type: Easing.OutCubic }
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.longAnim; easing.type: Easing.OutCubic }
        }
        remove: Transition {
            NumberAnimation { property: "opacity"; to: 0; duration: Theme.shortAnim }
        }
        displaced: Transition {
            NumberAnimation { property: "y"; duration: Theme.longAnim; easing.type: Easing.OutCubic }
            NumberAnimation { properties: "x"; to: 0; duration: Theme.longAnim }
            NumberAnimation { property: "opacity"; to: 1; duration: Theme.longAnim }
        }
    }
}
