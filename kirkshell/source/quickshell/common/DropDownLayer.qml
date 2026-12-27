import QtQuick

// The open list of a KComboBox, drawn above everything else in a window.
// Put one in the window (it fills it) and give it to the boxes as `popupLayer`.
Item {
    id: root

    property bool shown: false
    // [{ text, value, icon (optional), keywords (optional, also searched) }]
    property var options: []
    property var current
    property var pickFn: null
    // Where the keyboard was: the box, when it was opened with a key
    property Item backTo: null
    // Long lists (time zones, languages) get a box to type in, to find what
    // you're after
    property bool searching: false
    property string query: ""
    readonly property var shownOptions: {
        const words = query.toLowerCase().split(/\s+/).filter(w => w !== "");
        if (!searching || words.length === 0) return options;
        return options.filter(o => {
            const text = (o.text + " " + (o.keywords || "")).toLowerCase();
            return words.every(w => text.includes(w));
        });
    }
    onShownOptionsChanged: if (searching && query !== "") list.currentIndex = shownOptions.length > 0 ? 0 : -1

    anchors.fill: parent
    visible: shown
    z: 1000

    // Going to another window closes the list, as it would a menu (not in
    // windows that keep the keyboard to themselves)
    property bool closeWhenInactive: true
    readonly property bool windowActive: Window.active
    onWindowActiveChanged: if (!windowActive && closeWhenInactive) close()

    function same(a, b) {
        return JSON.stringify(a) === JSON.stringify(b);
    }

    function open(box, options, current, pick) {
        root.searching = options.length > 15;
        root.query = "";
        search.text = "";
        root.options = options;
        root.current = current;
        root.pickFn = pick;
        root.backTo = box.activeFocus ? box : null;
        const p = box.mapToItem(root, 0, 0);
        // as wide as its longest line; at the box's right end when the box
        // is on the right
        let widest = 0;
        for (const o of options) widest = Math.max(widest, metrics.advanceWidth(o.text) + (o.icon ? 26 : 0));
        const w = Math.min(root.width - 16, Math.max(box.width, 160, Math.min(440, Math.ceil(widest) + 52)));
        const h = Math.min(options.length * 32 + 8 + (searching ? 42 : 0), root.height - 16);
        const right = p.x + box.width / 2 > root.width / 2;
        frame.width = w;
        frame.height = h;
        frame.x = Math.max(8, Math.min(root.width - w - 8, right ? p.x + box.width - w : p.x));
        // below the box if there is room, else above it, else where it fits
        let y = p.y + box.height + 2;
        if (y + h > root.height - 8) {
            const above = p.y - 2 - h;
            y = above >= 8 ? above : Math.max(8, root.height - 8 - h);
        }
        frame.y = y;
        shown = true;
        let i = -1;
        for (let n = 0; n < options.length; n++)
            if (same(options[n].value, current)) i = n;
        list.currentIndex = i;
        if (i >= 0) list.positionViewAtIndex(i, ListView.Center);
        else list.positionViewAtBeginning();
        if (searching) search.forceFocus();
        else list.forceActiveFocus();
    }

    function close() {
        shown = false;
        if (backTo) backTo.forceActiveFocus();
        backTo = null;
    }

    function pick(i) {
        const o = shownOptions[i];
        if (!o) return;
        close();
        if (pickFn) pickFn(o.value);
    }

    PointerWatch { id: pointer }

    FontMetrics {
        id: metrics
        font.family: Theme.fontFamily
        font.pointSize: Theme.fontSize
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: root.close()
        onWheel: w => w.accepted = true
    }

    Frame {
        id: frame
        radius: Theme.cardRadius
        color: Theme.card

        KTextField {
            id: search
            visible: root.searching
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 4
            icon: "search"
            placeholder: "Search…"
            onTextChanged: root.query = text
            onAccepted: root.pick(list.currentIndex >= 0 ? list.currentIndex : 0)
            onKeyPressed: event => {
                if (event.key === Qt.Key_Down) {
                    list.incrementCurrentIndex();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up) {
                    list.decrementCurrentIndex();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Escape) {
                    root.close();
                    event.accepted = true;
                }
            }
        }

        KText {
            visible: root.searching && root.shownOptions.length === 0
            anchors.top: search.bottom
            anchors.topMargin: 12
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Nothing found"
            color: Theme.textMuted
        }

        ListView {
            id: list
            anchors.fill: parent
            anchors.margins: 4
            anchors.topMargin: root.searching ? search.height + 8 : 4
            clip: true
            model: root.shownOptions
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: true
            highlightMoveDuration: 0

            delegate: Item {
                id: entry

                required property var modelData
                required property int index

                width: ListView.view.width
                height: 32

                HoverRect {
                    anchors.fill: parent
                    hovered: list.currentIndex === entry.index
                    pressed: mouse.pressed
                }

                EntryIcon {
                    id: entryIcon
                    visible: !!entry.modelData.icon || appIcon
                    x: 18 - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    name: entry.modelData.icon || ""
                    appIcon: !!entry.modelData.appIcon
                    fallback: "application-x-executable"
                    size: appIcon ? 20 : 16
                }

                KText {
                    anchors.fill: parent
                    anchors.leftMargin: entryIcon.visible ? 36 : 10
                    anchors.rightMargin: 30
                    text: entry.modelData.text
                }

                LineIcon {
                    visible: root.same(entry.modelData.value, root.current)
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    name: "check"
                    size: 16
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: point()
                    onPositionChanged: point()
                    function point() {
                        if (pointer.moves(this) || list.moving) list.currentIndex = entry.index;
                    }
                    onClicked: root.pick(entry.index)
                }
            }

            Keys.onReturnPressed: root.pick(currentIndex)
            Keys.onEnterPressed: root.pick(currentIndex)
            Keys.onEscapePressed: root.close()
        }

        // Where in a long list you are
        Rectangle {
            visible: list.contentHeight > list.height
            anchors.right: parent.right
            anchors.rightMargin: 2
            y: list.y + (list.height - height) * (list.contentY / Math.max(1, list.contentHeight - list.height))
            width: 3
            height: Math.max(24, list.height * list.height / Math.max(1, list.contentHeight))
            radius: 1.5
            color: Theme.alpha(Theme.text, 0.3)
        }
    }
}
