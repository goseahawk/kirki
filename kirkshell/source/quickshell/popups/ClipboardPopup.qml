import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.services

// Clipboard history: click an entry to copy it again.
PanelPopup {
    id: root

    popupName: "clipboard"
    wantsKeyboard: true
    popupWidth: 400
    popupHeight: Math.min(500, 126 + Math.max(1, Clipboard.entries.length) * 42)
    radius: Theme.hugeRadius

    property string filter: ""
    readonly property var entries: {
        const f = filter.toLowerCase();
        if (f === "") return Clipboard.entries;
        return Clipboard.entries.filter(e => e.text.toLowerCase().includes(f));
    }

    onOpened: {
        search.text = "";
        list.currentIndex = 0;
        Clipboard.refresh();
        pointer.forget();
        search.forceFocus();
    }

    PointerWatch { id: pointer }

    function copy(e) {
        Clipboard.copy(e);
        Ui.close();
    }

    // The list starts anew with every change: stay where it was
    function remove(e) {
        const at = list.currentIndex;
        const y = list.contentY;
        Clipboard.remove(e);
        list.currentIndex = Math.max(0, Math.min(at, list.count - 1));
        list.contentY = Math.max(0, Math.min(y, list.contentHeight - list.height));
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10

        PopupHeader {
            title: "Clipboard"

            TextButton {
                visible: Clipboard.entries.length > 0
                text: "Clear All"
                onClicked: Clipboard.clear()
            }
        }

        KTextField {
            id: search
            Layout.fillWidth: true
            implicitHeight: 38
            radius: 19
            icon: "search"
            placeholder: "Search…"
            onTextChanged: { root.filter = text; list.currentIndex = 0; }
            onKeyPressed: event => {
                if (event.key === Qt.Key_Down) { list.currentIndex = Math.min(list.count - 1, list.currentIndex + 1); event.accepted = true; }
                else if (event.key === Qt.Key_Up) { list.currentIndex = Math.max(0, list.currentIndex - 1); event.accepted = true; }
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    const e = root.entries[list.currentIndex];
                    if (e) root.copy(e);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Delete && search.text === "") {
                    const e = root.entries[list.currentIndex];
                    if (e) root.remove(e);
                    event.accepted = true;
                }
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            model: root.entries
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: false

            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool selected: list.currentIndex === index

                width: list.width
                height: 40

                HoverRect {
                    anchors.fill: parent
                    hovered: row.selected
                    pressed: rowMouse.pressed
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: point()
                    onPositionChanged: point()
                    function point() {
                        if (pointer.moves(this) || list.moving) list.currentIndex = row.index;
                    }
                    onClicked: root.copy(row.modelData)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    spacing: 8

                    LineIcon {
                        visible: row.modelData.image
                        name: "image"
                        size: 16
                    }
                    KText {
                        text: row.modelData.image ? "Image" : row.modelData.text.replace(/\s+/g, " ").trim()
                        Layout.fillWidth: true
                    }
                    RoundButton {
                        visible: row.selected
                        size: 26
                        iconSize: 16
                        icon: "x"
                        tooltip: "Remove"
                        onClicked: root.remove(row.modelData)
                    }
                }
            }

            KText {
                anchors.centerIn: parent
                visible: list.count === 0
                text: Clipboard.entries.length === 0 ? "Clipboard is empty" : "No matches"
                color: Theme.textMuted
            }
        }
    }
}
