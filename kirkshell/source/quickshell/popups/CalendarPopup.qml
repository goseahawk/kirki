import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.services
import qs.notifications

// The clock's pop-up: today's date, the month, and the notifications you
// have not closed yet, with Do Not Disturb under them
PanelPopup {
    id: root

    popupName: "calendar"
    popupWidth: 380
    // as tall as its notifications need, up to a point
    popupHeight: Math.round(Math.min(top.implicitHeight + notes.wanted + 78, 720, (targetScreen ? targetScreen.height : 900) - Settings.panelHeight - 40))
    radius: Theme.hugeRadius

    property date month_: new Date()
    readonly property int year: month_.getFullYear()
    readonly property int month: month_.getMonth()
    readonly property bool thisMonth: year === clock.date.getFullYear() && month === clock.date.getMonth()

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    onOpened: {
        month_ = new Date();
        Notifs.markRead();
    }

    function shiftMonth(n) {
        month_ = new Date(year, month + n, 1);
    }

    // The 42 days shown, starting on the locale's first day of the week
    readonly property var days: {
        const first = new Date(year, month, 1);
        const start = Qt.locale().firstDayOfWeek % 7;
        const offset = (first.getDay() - start + 7) % 7;
        const list = [];
        for (let i = 0; i < 42; i++) list.push(new Date(year, month, 1 - offset + i));
        return list;
    }

    function sameDay(a, b) {
        return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
    }

    // The long date, without the day of the week (that is above it)
    readonly property string dateText: {
        const f = Qt.locale().dateFormat(Locale.LongFormat).replace(/d{3,4}/, "").replace(/^[\s,،、.]+|[\s,،、]+$/g, "");
        return Qt.locale().toString(clock.date, f);
    }

    ColumnLayout {
        id: top
        x: 16
        y: 16
        width: root.popupWidth - 32
        spacing: 0

        KText {
            Layout.leftMargin: 4
            text: Qt.locale().toString(clock.date, "dddd")
            font.pointSize: Theme.fontSize + 6.5
            font.weight: Font.DemiBold
        }
        KText {
            Layout.leftMargin: 4
            text: root.dateText
            color: Theme.textMuted
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.topMargin: 12
            spacing: 6

            KText {
                Layout.fillWidth: true
                text: Qt.locale().standaloneMonthName(root.month) + " " + root.year
                font.weight: Font.Medium
            }
            PillButton {
                visible: !root.thisMonth
                text: "Today"
                onClicked: root.month_ = new Date()
            }
            RoundButton { icon: "chevron-left"; tooltip: "Previous month"; onClicked: root.shiftMonth(-1) }
            RoundButton { icon: "chevron-right"; tooltip: "Next month"; onClicked: root.shiftMonth(1) }
        }

        Grid {
            id: grid
            Layout.fillWidth: true
            Layout.topMargin: 6
            // (a grid only knows its height once drawn, and the pop-up would
            // open without it, then grow)
            Layout.preferredHeight: 22 + 6 * 34
            columns: 7

            Repeater {
                model: 7
                KText {
                    required property int index
                    width: grid.width / 7
                    height: 22
                    text: Qt.locale().dayName((Qt.locale().firstDayOfWeek + index) % 7, Locale.NarrowFormat)
                    color: Theme.textMuted
                    font.pointSize: Theme.smallFontSize
                    font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter
                }
            }

            Repeater {
                model: root.days

                Item {
                    id: day
                    required property var modelData
                    readonly property bool today: root.sameDay(modelData, clock.date)
                    readonly property bool inMonth: modelData.getMonth() === root.month

                    width: grid.width / 7
                    height: 34

                    Rectangle {
                        anchors.centerIn: parent
                        width: 31
                        height: 31
                        radius: width / 2
                        color: Theme.accentFill
                        visible: day.today
                    }

                    KText {
                        anchors.centerIn: parent
                        text: day.modelData.getDate()
                        color: day.today ? Theme.accentText : day.inMonth ? Theme.text : Theme.textMuted
                        font.weight: day.today ? Font.DemiBold : Font.Normal
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: 12
            Layout.preferredHeight: 1
            color: Theme.edge
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.topMargin: 8
            Layout.preferredHeight: 26
            spacing: 6

            KText {
                Layout.fillWidth: true
                text: "Notifications"
                color: Theme.textMuted
                font.weight: Font.DemiBold
            }
            TextButton {
                visible: Notifs.count > 0
                text: "Clear All"
                onClicked: Notifs.clearAll()
            }
        }
    }

    // The notifications, newest first
    ListView {
        id: notes

        readonly property int wanted: count > 0 ? contentHeight : 44

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.top: top.bottom
        anchors.topMargin: 8
        anchors.bottom: bottom.top
        anchors.bottomMargin: 6
        clip: true
        spacing: 8
        model: ScriptModel { values: Notifs.entries }
        boundsBehavior: Flickable.StopAtBounds

        delegate: NotificationCard {
            required property var modelData
            entry: modelData
            width: notes.width
            inHistory: true
        }

        KText {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 10
            visible: notes.count === 0
            text: "Nothing new"
            color: Theme.textMuted
        }
    }

    RowLayout {
        id: bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        anchors.bottomMargin: 8
        height: 40
        spacing: 12

        KText {
            Layout.fillWidth: true
            text: "Do Not Disturb"
            font.weight: Font.Medium
        }
        RoundButton {
            icon: "settings"
            tooltip: "Notification Settings"
            fill: 0
            onClicked: { Ui.close(); Ui.openSettings("notifications"); }
        }
        KSwitch {
            checked: Notifs.dnd
            onToggled: on => Notifs.setDnd(on)
        }
    }

    // Scroll over the month to change it
    WheelHandler {
        target: null
        parent: grid
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            const steps = wheelSteps.take(event);
            if (steps !== 0) root.shiftMonth(steps > 0 ? -1 : 1);
        }
    }

    WheelSteps {
        id: wheelSteps
        fingers: 600
        sideways: true
    }
}
