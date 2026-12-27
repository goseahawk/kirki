import QtQuick
import qs.common

// A button in the tray (Kirkshell's own: hidden icons, media, keyboard
// layout, clipboard)
Item {
    id: root

    required property var panel
    property string icon: ""
    // Words shown instead of an icon (the keyboard layout)
    property string label: ""
    property string tooltip: ""
    property string subtext: ""
    // The pop-up this icon opens, if any
    property string popupName: ""
    property bool dimmed: false
    readonly property bool open: popupName !== "" && Ui.popup === popupName && Ui.popupScreen === panel.screen
    readonly property bool hovered: mouse.containsMouse

    signal clicked(var mouse)
    // The scroll wheel turned: so many steps up (below zero, down)
    signal wheel(int steps)

    implicitWidth: Math.max(panel.iconSize, label.visible ? label.implicitWidth : 0) + 12
    implicitHeight: panel.thickness

    function togglePopup() {
        if (popupName !== "") panel.togglePopup(popupName, root);
    }

    HoverRect {
        anchors.fill: parent
        anchors.topMargin: 7
        anchors.bottomMargin: 7
        hovered: root.hovered
        pressed: mouse.pressed
        checked: root.open
    }

    LineIcon {
        visible: root.label === ""
        anchors.centerIn: parent
        name: root.icon
        size: root.panel.lineIconSize
        opacity: root.dimmed ? 0.55 : 1
    }

    KText {
        id: label
        visible: root.label !== ""
        anchors.centerIn: parent
        text: root.label
        font.weight: Font.DemiBold
        opacity: root.dimmed ? 0.55 : 1
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onClicked: m => {
            if (m.button === Qt.LeftButton && root.popupName !== "") root.togglePopup();
            root.clicked(m);
        }
        onWheel: w => {
            const steps = wheelSteps.take(w);
            if (steps !== 0) root.wheel(steps);
        }
    }

    WheelSteps {
        id: wheelSteps
        fingers: 600
    }

    Tooltip {
        target: root
        show: root.hovered && !root.open
        text: root.tooltip
        subtext: root.subtext
    }
}
