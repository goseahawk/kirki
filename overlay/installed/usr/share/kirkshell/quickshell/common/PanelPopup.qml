import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

// A pop-up that opens above the panel, next to the button that opened it.
// See-through, with Hyprland's blur behind it (solid with Reduce
// transparency), and it grows into place as it opens. Closes when you click
// elsewhere or press Escape.
PanelWindow {
    id: root

    required property string popupName
    // The screen of the panel this pop-up belongs to
    property var targetScreen: null
    // The panel this pop-up belongs to (clicks on it do not close the pop-up)
    property var panelWindow: null
    // Ask for the keyboard (for pop-ups with text boxes)
    property bool wantsKeyboard: false
    // Stick to the left or right end of the screen instead of the button
    property string side: ""
    property int popupWidth: 360
    property int popupHeight: 400
    property real radius: Theme.bigRadius

    default property alias content: body.data
    readonly property bool shown: Ui.popup === popupName && Ui.popupScreen === targetScreen
    // (room for the shadow)
    readonly property int pad: 18

    signal opened

    screen: targetScreen
    visible: shown
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "kirkshell-popup"
    WlrLayershell.keyboardFocus: wantsKeyboard ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

    anchors {
        bottom: true
        left: true
    }

    implicitWidth: popupWidth + pad * 2
    implicitHeight: popupHeight + pad + 8

    margins {
        bottom: 0
        left: {
            const w = targetScreen ? targetScreen.width : 1920;
            let x;
            if (side === "left") x = 8;
            else if (side === "right") x = w - popupWidth - 8;
            else x = Ui.popupX - popupWidth / 2;
            x = Math.max(8, Math.min(w - popupWidth - 8, x));
            return Math.round(x - pad);
        }
    }

    mask: Region { item: area }

    function appear() {
        body.forceActiveFocus();
        growing.restart();
        opened();
    }

    onShownChanged: if (shown) appear()
    // (pop-ups made only when they open are shown from the start)
    Component.onCompleted: if (shown) appear()

    HyprlandFocusGrab {
        active: root.shown && Ui.inHyprland
        windows: root.panelWindow ? [root, root.panelWindow] : [root]
        onCleared: if (root.shown) Ui.close()
    }

    // Where the pop-up takes clicks (the shadow round it does not)
    Item {
        id: area
        x: root.pad
        y: root.pad
        width: root.popupWidth
        height: root.popupHeight
    }

    Item {
        id: stage
        x: root.pad
        y: root.pad
        width: root.popupWidth
        height: root.popupHeight
        transformOrigin: Item.Bottom

        Frame {
            anchors.fill: parent
            radius: root.radius
            color: Theme.glassSurface
        }

        FocusScope {
            id: body
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: Ui.close()
        }
    }

    ParallelAnimation {
        id: growing
        NumberAnimation { target: stage; property: "opacity"; from: 0; to: 1; duration: Theme.popAnim; easing.type: Easing.OutCubic }
        NumberAnimation { target: stage; property: "scale"; from: 0.96; to: 1; duration: Theme.popAnim; easing.type: Easing.OutCubic }
        NumberAnimation { target: stage; property: "y"; from: root.pad + 8; to: root.pad; duration: Theme.popAnim; easing.type: Easing.OutCubic }
    }
}
