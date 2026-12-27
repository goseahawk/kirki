import QtQuick
import Quickshell
import qs.common
import qs.services

// The clock, on one line with the date. A dot in the accent color says
// there are notifications you haven't seen; a crossed-out bell, that Do Not
// Disturb is on. Click for the calendar and your notifications.
Item {
    id: root

    required property var panel
    readonly property bool open: Ui.popup === "calendar" && Ui.popupScreen === panel.screen
    readonly property bool unseen: Notifs.unread > 0 && !Notifs.dnd

    implicitWidth: line.implicitWidth + 24
    implicitHeight: panel.thickness

    SystemClock {
        id: clock
        precision: Settings.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    readonly property string timeFormat: Settings.timeFormat(Settings.showSeconds)

    HoverRect {
        anchors.fill: parent
        anchors.topMargin: 7
        anchors.bottomMargin: 7
        hovered: mouse.containsMouse
        pressed: mouse.pressed
        checked: root.open
    }

    Row {
        id: line
        anchors.centerIn: parent
        spacing: 8

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.unseen
            width: 7
            height: 7
            radius: 3.5
            color: Theme.accent
        }

        LineIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: Notifs.dnd
            name: "bell-off"
            size: 16
        }

        KText {
            // (on one line with the time, also if a word in either is from
            // another font)
            anchors.baseline: time.baseline
            visible: Settings.showDate
            text: Settings.dateText(clock.date, "ddd MMM d")
            color: root.open ? Theme.text : Theme.textMuted
        }

        KText {
            id: time
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.formatTime(clock.date, root.timeFormat)
            font.weight: Font.Medium
            font.features: { "tnum": 1 }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.panel.togglePopup("calendar", root)
    }

    Tooltip {
        target: root
        show: mouse.containsMouse && !root.open
        text: Qt.locale().toString(clock.date, Qt.locale().dateFormat(Locale.LongFormat))
        subtext: Notifs.dnd ? "Do Not Disturb is on"
                 : Notifs.unread === 1 ? "1 new notification"
                 : Notifs.unread > 1 ? Notifs.unread + " new notifications" : ""
    }
}
