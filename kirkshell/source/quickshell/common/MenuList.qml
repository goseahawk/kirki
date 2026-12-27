import QtQuick
import QtQuick.Layouts

// A list of menu entries, like a context menu's contents.
// entries: [{ text, icon, enabled, checked, separator, header, run: function,
//             submenu: [entries], appIcon: true if the icon is an app's }]
// An entry with a submenu shows it in place of the list, with a way back.
Item {
    id: root

    property var entries: []
    property int menuWidth: 240
    // Index of the entry under the keyboard selection
    property int current: -1
    // The entries of the submenu that is open, if one is
    property var submenu: null
    readonly property var shown: submenu
        ? [{ text: "Back", icon: "chevron-left", back: true }, { separator: true }].concat(submenu)
        : entries

    signal triggered

    implicitWidth: menuWidth
    implicitHeight: col.implicitHeight + 8

    onEntriesChanged: {
        submenu = null;
        current = -1;
    }

    function activate(i) {
        const e = shown[i];
        if (!e || e.separator || e.header || e.enabled === false) return;
        if (e.back) {
            submenu = null;
            current = -1;
            return;
        }
        if (e.submenu) {
            submenu = e.submenu;
            current = -1;
            return;
        }
        root.triggered();
        if (e.run) e.run();
    }

    function move(step) {
        if (shown.length === 0) return;
        let i = current;
        for (let n = 0; n < shown.length; n++) {
            i = (i + step + shown.length) % shown.length;
            const e = shown[i];
            if (!e.separator && !e.header && e.enabled !== false) { current = i; return; }
        }
    }

    Keys.onUpPressed: move(-1)
    Keys.onDownPressed: move(1)
    Keys.onReturnPressed: activate(current)
    Keys.onEnterPressed: activate(current)
    Keys.onRightPressed: if (shown[current] && shown[current].submenu) activate(current)
    Keys.onLeftPressed: if (submenu) { submenu = null; current = -1; }

    ColumnLayout {
        id: col
        x: 4
        y: 4
        width: root.width - 8
        spacing: 0

        Repeater {
            model: root.shown

            Item {
                id: entry

                required property var modelData
                required property int index
                readonly property bool isSeparator: !!modelData.separator
                readonly property bool isHeader: !!modelData.header
                readonly property bool usable: !isSeparator && !isHeader && modelData.enabled !== false

                Layout.fillWidth: true
                implicitHeight: isSeparator ? 9 : isHeader ? 28 : 34

                Rectangle {
                    visible: entry.isSeparator
                    anchors.verticalCenter: parent.verticalCenter
                    x: 8
                    width: parent.width - 16
                    height: 1
                    color: Theme.line
                }

                HoverRect {
                    anchors.fill: parent
                    visible: entry.usable
                    hovered: mouse.containsMouse || root.current === entry.index
                    pressed: mouse.pressed
                }

                RowLayout {
                    visible: !entry.isSeparator
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    EntryIcon {
                        name: entry.modelData.icon || ""
                        appIcon: !!entry.modelData.appIcon
                        color: entry.usable ? Theme.text : Theme.textMuted
                        visible: !entry.isHeader
                    }

                    KText {
                        text: entry.modelData.text || ""
                        Layout.fillWidth: true
                        font.weight: entry.isHeader ? Font.DemiBold : Font.Normal
                        color: entry.usable ? Theme.text : Theme.textMuted
                    }

                    // Check mark for options that are on
                    LineIcon {
                        visible: entry.modelData.checked === true
                        name: "check"
                        size: 16
                        color: entry.usable ? Theme.text : Theme.textMuted
                    }

                    // An arrow for an entry with a submenu
                    LineIcon {
                        visible: !!entry.modelData.submenu
                        name: "chevron-right"
                        size: 16
                    }
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    enabled: entry.usable
                    hoverEnabled: true
                    onEntered: root.current = entry.index
                    onClicked: root.activate(entry.index)
                }
            }
        }
    }
}
