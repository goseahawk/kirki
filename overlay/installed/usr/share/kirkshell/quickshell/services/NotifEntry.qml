import QtQuick
import Quickshell.Services.Notifications
import qs.common

// One notification in the list, with the timer that hides its pop-up
QtObject {
    id: root

    required property var notification
    property date time: new Date()
    property bool popup: true
    property bool hovered: false

    // as long as Kirkshell Settings says, longer for long ones, unless the
    // app asks for another time; urgent ones stay until closed
    readonly property int timeout: {
        const n = notification;
        const base = Math.max(1, Settings.notificationSeconds) * 1000;
        if (!n) return base;
        if (n.urgency === NotificationUrgency.Critical) return 0;
        if (n.expireTimeout > 0) return Math.max(2000, n.expireTimeout);
        return base + Math.min(base, (n.body || "").length * 25);
    }

    signal hide
    // The app sent it again with other words
    signal updated

    // It has just come (again): the pop-up stays as long as a new one
    function renew() {
        time = new Date();
        if (timer.running) timer.restart();
    }

    property Connections changes: Connections {
        target: root.notification
        // (once for both)
        function onSummaryChanged() { Qt.callLater(root.updated); }
        function onBodyChanged() { Qt.callLater(root.updated); }
    }

    property Timer timer: Timer {
        interval: root.timeout
        running: root.popup && root.timeout > 0 && !root.hovered
        onTriggered: root.hide()
    }
}
