import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common

// Asks for a file name (New Folder, Rename), in the middle of the screen.
// open({ title, label, text, okText, selectBase, accept }): accept(name,
// done) does the work and calls done("") when it worked, or done(why not)
// to show that and ask again.
PanelWindow {
    id: root

    property string title: ""
    property string label: ""
    property string okText: "OK"
    property string error: ""
    property bool busy: false
    property var accept: null
    property bool shown: false

    function open(o) {
        title = o.title || "";
        label = o.label || "Name:";
        okText = o.okText || "OK";
        accept = o.accept || null;
        error = "";
        busy = false;
        field.text = o.text || "";
        shown = true;
        field.forceFocus();
        // the name without its extension, as Dolphin does
        const dot = field.text.lastIndexOf(".");
        if (o.selectBase && dot > 0) field.input.select(0, dot);
        else field.input.selectAll();
    }

    function close() {
        shown = false;
        accept = null;
    }

    function problem(name) {
        if (name === "") return "Type a name.";
        if (name.indexOf("/") >= 0) return "A name cannot contain “/”.";
        if (name === "." || name === "..") return "That name is not allowed.";
        return "";
    }

    function ok() {
        if (busy) return;
        const name = field.text.trim();
        error = problem(name);
        if (error !== "" || !accept) return;
        busy = true;
        accept(name, why => {
            busy = false;
            if (why) {
                error = why;
                field.forceFocus();
            } else {
                close();
            }
        });
    }

    visible: shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kirkshell-dialog"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    implicitWidth: 456
    implicitHeight: body.implicitHeight + 80

    HyprlandFocusGrab {
        active: root.shown && Ui.inHyprland
        windows: [root]
        onCleared: root.close()
    }

    Frame {
        anchors.fill: parent
        anchors.margins: 18
        radius: Theme.hugeRadius
        color: Theme.glassSurface
    }

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 40
        spacing: 12

        KText {
            Layout.fillWidth: true
            text: root.title
            font.pointSize: Theme.fontSize + 2
            font.weight: Font.DemiBold
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            KText { text: root.label }

            KTextField {
                id: field
                Layout.fillWidth: true
                onAccepted: root.ok()
                onKeyPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        root.close();
                        event.accepted = true;
                    }
                }
            }
        }

        KText {
            Layout.fillWidth: true
            visible: root.error !== ""
            text: root.error
            color: Theme.negative
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Item { Layout.fillWidth: true }

            KButton {
                text: "Cancel"
                onClicked: root.close()
            }

            KButton {
                text: root.okText
                primary: true
                enabled: !root.busy
                onClicked: root.ok()
            }
        }
    }
}
