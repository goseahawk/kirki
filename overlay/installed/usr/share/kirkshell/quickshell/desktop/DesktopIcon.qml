import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services

// One file on the desktop: its icon (or the picture itself) and its name
// under it.
Item {
    id: root

    // { name, path, isDir, mime, icon, modified }
    required property var item
    required property var desktop

    readonly property var cell: desktop.cells[item.name] || null
    readonly property bool selected: !!desktop.selected[item.name]
    readonly property bool hovered: area.containsMouse && !desktop.dragging
    readonly property bool dropTarget: desktop.dropTarget === item.name
    readonly property bool isCurrent: desktop.current === item.name
    readonly property int iconSize: desktop.iconSize
    // (shown faded while it is being dragged)
    readonly property bool lifted: desktop.dragging && desktop.dragNames.indexOf(item.name) >= 0
    // A white name on a dark wallpaper, a dark one on a bright one
    readonly property color words: desktop.bright ? Theme.ink : "white"
    readonly property color behind: desktop.bright ? Theme.bone : Theme.ink

    // A .desktop file shows the app's name and icon, as in Plasma
    readonly property bool isLauncher: !item.isDir && /\.desktop$/i.test(item.name)
    property string launcherName: ""
    property string launcherIcon: ""

    readonly property string label: isLauncher && launcherName !== "" ? launcherName : item.name
    readonly property string iconName: isLauncher && launcherIcon !== "" ? launcherIcon : item.icon
    readonly property bool preview: DesktopFiles.canPreview(item.mime)
    // (the name is longer than the two lines there is room for)
    readonly property bool expanded: name.lineCount > 2

    // All that changes how it looks (but the colors and fonts, which
    // wallpaper/Wallpaper.qml knows about): the desktop is drawn again then
    readonly property var look: [cell, width, height, hovered, selected, dropTarget, lifted, focused, label,
        themeIcon.source, themeIcon.status, picture.status]
    onLookChanged: desktop.changed()
    // (the keyboard is on it)
    readonly property bool focused: isCurrent && desktop.keyNav && desktop.hasKeys

    visible: cell !== null
    x: cell ? desktop.cellX(cell.c) : 0
    y: cell ? desktop.cellY(cell.r) : 0
    width: desktop.cellW
    height: desktop.cellH
    // (a whole name shown over the icon below goes on top of it)
    z: hovered ? 4 : expanded ? 3 : selected ? 2 : 1
    opacity: lifted ? 0.45 : 1

    Behavior on x { enabled: !root.desktop.dragging; NumberAnimation { duration: Theme.shortAnim; easing.type: Easing.OutCubic } }
    Behavior on y { enabled: !root.desktop.dragging; NumberAnimation { duration: Theme.shortAnim; easing.type: Easing.OutCubic } }

    FileView {
        path: root.isLauncher ? root.item.path : ""
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.readLauncher(text())
    }

    function readLauncher(text) {
        const lang = (Quickshell.env("LANG") || "").split(".")[0];
        const short = lang.split("_")[0];
        let inEntry = false;
        const keys = {};
        for (const raw of text.split("\n")) {
            const line = raw.trim();
            if (line.startsWith("[")) {
                inEntry = line === "[Desktop Entry]";
                continue;
            }
            const eq = line.indexOf("=");
            if (!inEntry || eq <= 0) continue;
            keys[line.slice(0, eq).trim()] = line.slice(eq + 1).trim();
        }
        launcherName = keys["Name[" + lang + "]"] || keys["Name[" + short + "]"] || keys["Name"] || "";
        launcherIcon = keys["Icon"] || "";
    }

    // Behind the name, so that it reads on any part of the wallpaper (it
    // hardly shows, being as dark or as light as most of the picture)
    Rectangle {
        anchors.centerIn: name
        width: name.contentWidth + 14
        height: name.contentHeight + 4
        radius: 7
        color: Theme.alpha(root.behind, root.selected || root.hovered || root.dropTarget ? 0.85 : 0.6)
    }

    // The highlight behind the icon and name
    Rectangle {
        id: highlight
        x: 4
        y: 2
        width: parent.width - 8
        height: icon.height + 8 + name.height + 6
        radius: Theme.radius
        // (solid when the whole name is shown over the icon below)
        color: root.selected ? (root.expanded ? Theme.mix(Theme.alpha(root.behind, 0.96), Theme.accent, 0.5)
                                              : Theme.alpha(Theme.accent, root.hovered ? 0.48 : 0.38))
            : root.hovered || root.dropTarget ? (root.expanded ? Theme.mix(Theme.alpha(root.behind, 0.96), root.words, 0.1)
                                                               : Theme.alpha(root.words, root.desktop.bright ? 0.1 : 0.16))
            : "transparent"
        border.width: root.focused ? 1 : 0
        border.color: Theme.alpha(root.words, 0.5)
    }

    Item {
        id: icon
        anchors.horizontalCenter: parent.horizontalCenter
        y: 6
        width: root.iconSize
        height: root.iconSize

        KIcon {
            id: themeIcon
            anchors.fill: parent
            visible: !picture.visible
            name: root.iconName
            fallback: root.item.icon !== "" ? root.item.icon : "unknown"
            implicitSize: root.iconSize
        }

        // A picture shows itself
        Image {
            id: picture
            anchors.fill: parent
            visible: root.preview && status === Image.Ready
            source: root.preview ? DesktopFiles.fileUrl(root.item.path) + "#" + root.item.modified : ""
            sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: false
            smooth: true
            mipmap: true
        }

    }

    Text {
        id: name
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: icon.bottom
        anchors.topMargin: 6
        width: parent.width - 14
        text: root.label
        color: root.words
        font.family: Theme.fontFamily
        font.pointSize: Theme.fontSize
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        maximumLineCount: root.hovered || root.selected ? 6 : 2
        elide: Text.ElideRight
        textFormat: Text.PlainText
    }

    MouseArea {
        id: area

        property real pressX: 0
        property real pressY: 0
        property bool maybeDrag: false

        x: highlight.x
        y: highlight.y
        width: highlight.width
        height: highlight.height
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: root.desktop.singleClick ? Qt.PointingHandCursor : Qt.ArrowCursor

        onPressed: mouse => {
            const d = root.desktop;
            d.keyNav = false;
            const ctrl = (mouse.modifiers & Qt.ControlModifier) !== 0;
            const shift = (mouse.modifiers & Qt.ShiftModifier) !== 0;
            if (mouse.button === Qt.RightButton) {
                if (!root.selected) d.select([root.item.name]);
                d.current = root.item.name;
                const p = area.mapToItem(d, mouse.x, mouse.y);
                d.openItemMenu(p.x, p.y);
                return;
            }
            if (shift) d.selectRange(root.item.name);
            else if (ctrl) d.toggle(root.item.name);
            else if (!root.selected) d.select([root.item.name]);
            if (!shift) d.current = root.item.name;
            area.pressX = mouse.x;
            area.pressY = mouse.y;
            area.maybeDrag = !ctrl && !shift;
        }

        onPositionChanged: mouse => {
            if (!area.maybeDrag || !area.pressed) return;
            if (Math.abs(mouse.x - area.pressX) + Math.abs(mouse.y - area.pressY) < Qt.styleHints.startDragDistance) return;
            area.maybeDrag = false;
            const p = area.mapToItem(root.desktop, area.pressX, area.pressY);
            root.desktop.startDrag(root.item.name, p.x, p.y);
        }

        onReleased: mouse => {
            const wasClick = area.maybeDrag;
            area.maybeDrag = false;
            if (mouse.button !== Qt.LeftButton) return;
            const d = root.desktop;
            d.takeKeys();
            if (!wasClick) return;
            // a click on one of several selected ones selects just it
            const mods = mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier);
            if (!mods && Object.keys(d.selected).length > 1) d.select([root.item.name]);
            if (d.singleClick && !mods) d.openItems([root.item]);
        }

        onDoubleClicked: mouse => {
            if (mouse.button !== Qt.LeftButton || root.desktop.singleClick) return;
            root.desktop.openItems([root.item]);
        }

        onCanceled: area.maybeDrag = false
    }
}
