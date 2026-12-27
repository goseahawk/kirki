import QtQuick
import Quickshell
import Quickshell.Services.SystemTray

// An app's tray icon (StatusNotifierItem): click to activate, right-click
// for its menu, scroll to send scroll events. Icons without a menu here
// (older apps' icons, through kirkshell-xembed-tray) get the right click
// and open their own.
Item {
    id: root

    required property var item
    // Panel or pop-up window this icon is in (menus open from it)
    property var panel: null
    property var menuWindow: panel
    property int iconSize: panel ? panel.iconSize : 22
    property bool showTitle: false
    readonly property bool hovered: mouse.containsMouse

    implicitWidth: showTitle ? 200 : iconSize + 12
    implicitHeight: showTitle ? 36 : (panel ? panel.thickness : iconSize + 12)

    function openMenu() {
        if (!item.hasMenu || !menuWindow) return;
        const p = root.mapToItem(null, 0, 0);
        item.display(menuWindow, Math.round(p.x), Math.round(p.y));
    }

    HoverRect {
        anchors.fill: parent
        anchors.topMargin: root.showTitle ? 0 : 7
        anchors.bottomMargin: root.showTitle ? 0 : 7
        hovered: root.hovered
        pressed: mouse.pressed
        color: root.item.status === Status.NeedsAttention ? Theme.alpha(Theme.neutral, 0.3)
             : mouse.pressed ? Theme.pressed : root.hovered ? Theme.hover : "transparent"
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        x: root.showTitle ? 8 : (root.width - width) / 2
        spacing: 8

        KIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: root.item.icon
            fallback: "application-x-executable"
            implicitSize: root.iconSize
        }

        KText {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.showTitle
            width: root.width - root.iconSize - 24
            text: root.item.tooltipTitle || root.item.title || root.item.id
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onClicked: m => {
            if (m.button === Qt.LeftButton) {
                if (root.item.onlyMenu) root.openMenu();
                else root.item.activate();
            } else if (m.button === Qt.MiddleButton) {
                root.item.secondaryActivate();
            } else if (root.item.hasMenu) {
                root.openMenu();
            } else {
                root.item.secondaryActivate();
            }
        }
        onWheel: w => {
            if (w.angleDelta.y !== 0) root.item.scroll(w.angleDelta.y, false);
            else if (w.angleDelta.x !== 0) root.item.scroll(w.angleDelta.x, true);
        }
    }

    Tooltip {
        target: root
        show: root.hovered && !root.showTitle
        text: root.item.tooltipTitle || root.item.title || root.item.id
        subtext: root.item.tooltipDescription
    }
}
