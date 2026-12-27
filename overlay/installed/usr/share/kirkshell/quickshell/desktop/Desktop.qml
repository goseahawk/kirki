import QtQuick
import Quickshell
import qs.common
import qs.services

// The desktop of one screen, like Plasma's: the files in the Desktop folder
// as icons (on one screen), and a menu when you right-click it.
//  * click an icon to select it (Ctrl adds to the selection), drag over the
//    desktop to select several, double-click to open (one click if set so
//    in Kirkshell Settings > Desktop, which KDE apps share)
//  * drag icons to move them (they stay where you put them), onto a folder
//    to move them into it, or into an app; drop files from Dolphin to copy
//    or move them here
//  * keys: Delete, F2 (rename), Enter, Ctrl+A, Ctrl+C, Ctrl+V, arrows
Item {
    id: root

    required property var screen
    // Whether the picture behind it is a bright one
    property bool bright: false
    // Something on it looks different now, and has to be drawn again (the
    // window is drawn only then: see wallpaper/Wallpaper.qml)
    signal changed()
    readonly property bool showIcons: Settings.desktopIcons && DesktopFiles.screen === screen
    readonly property bool singleClick: Theme.value("KDE", "SingleClick", "false") === "true"

    // The grid the icons sit on, leaving room for the panel
    readonly property int iconSize: Math.max(16, Settings.desktopIconSize)
    readonly property int lineHeight: Math.ceil(metrics.height)
    readonly property int cellW: iconSize + 56
    readonly property int cellH: iconSize + 22 + lineHeight * 2
    readonly property int margin: 10
    readonly property int bottomSpace: Math.max(32, Settings.panelHeight) + (Settings.floatingPanel ? 16 : 0)
    readonly property int cols: Math.max(1, Math.floor((width - 2 * margin) / cellW))
    readonly property int rows: Math.max(1, Math.floor((height - 2 * margin - bottomSpace) / cellH))

    readonly property var items: folder.item ? folder.item.items : []
    readonly property bool folderReady: folder.item ? folder.item.ready : false

    // file name → { c, r }
    property var cells: ({})
    // file name → true
    property var selected: ({})
    // The icon the keyboard is on, and whether to show it (once the
    // arrow keys have been used)
    property string current: ""
    property bool keyNav: false
    // Names of files on their way (copied, dropped, made): their places are
    // kept until they show up. name → when.
    property var pending: ({})

    property bool dragging: false
    property var dragNames: []
    property point dragFrom: Qt.point(0, 0)
    // The folder under something being dragged
    property string dropTarget: ""

    FontMetrics {
        id: metrics
        font.family: Theme.fontFamily
        font.pointSize: Theme.fontSize
    }

    Loader {
        id: folder
        active: root.showIcons
        sourceComponent: DesktopFolder {}
    }

    // Lay the icons out again when the files, the grid or the saved places
    // change
    onItemsChanged: { layoutLater.restart(); changed(); }
    onColsChanged: layoutLater.restart()
    onRowsChanged: layoutLater.restart()
    onShowIconsChanged: {
        if (!showIcons) { selected = {}; cells = {}; }
        changed();
    }

    Connections {
        target: DesktopFiles
        function onPositionsLoadedChanged() { layoutLater.restart(); }
    }

    Timer {
        id: layoutLater
        interval: 0
        onTriggered: root.relayout()
    }

    // The grid ---------------------------------------------------------------

    function cellX(c) { return margin + c * cellW; }
    function cellY(r) { return margin + r * cellH; }
    function key(c, r) { return c + "," + r; }

    function cellAt(x, y) {
        return {
            c: Math.max(0, Math.min(cols - 1, Math.floor((x - margin) / cellW))),
            r: Math.max(0, Math.min(rows - 1, Math.floor((y - margin) / cellH)))
        };
    }

    function itemAt(x, y) {
        const c = Math.floor((x - margin) / cellW);
        const r = Math.floor((y - margin) / cellH);
        for (const it of items) {
            const p = cells[it.name];
            if (p && p.c === c && p.r === r) return it;
        }
        return null;
    }

    function itemNamed(name) {
        for (const it of items)
            if (it.name === name) return it;
        return null;
    }

    // The free cell nearest to c, r
    function nearestFree(c, r, used) {
        let best = null;
        let bestD = 0;
        for (let cc = 0; cc < cols; cc++) {
            for (let rr = 0; rr < rows; rr++) {
                if (used[key(cc, rr)]) continue;
                const d = (cc - c) * (cc - c) + (rr - r) * (rr - r);
                if (best === null || d < bestD) {
                    best = { c: cc, r: rr };
                    bestD = d;
                }
            }
        }
        return best || { c: Math.max(0, Math.min(cols - 1, c)), r: Math.max(0, Math.min(rows - 1, r)) };
    }

    // Saved places first; the rest (new files) go in the first free cells,
    // down the columns from the top left, as in Plasma, and are saved there
    function relayout() {
        if (!showIcons || !DesktopFiles.positionsLoaded) return;
        const saved = DesktopFiles.positions || {};
        const save = Object.assign({}, saved);
        let changed = false;
        const used = {};
        const out = {};
        const rest = [];
        const present = {};
        for (const it of items) {
            present[it.name] = true;
            const p = saved[it.name];
            if (p && p[0] >= 0 && p[1] >= 0 && p[0] < cols && p[1] < rows && !used[key(p[0], p[1])]) {
                used[key(p[0], p[1])] = true;
                out[it.name] = { c: p[0], r: p[1] };
            } else {
                rest.push(it);
            }
        }
        let c = 0, r = 0;
        for (const it of rest) {
            while (c < cols && used[key(c, r)]) {
                if (++r >= rows) { r = 0; c++; }
            }
            if (c >= cols) {
                // no room left: on top of the last one
                out[it.name] = { c: cols - 1, r: rows - 1 };
                continue;
            }
            used[key(c, r)] = true;
            out[it.name] = { c: c, r: r };
            // (one that is off a grid made smaller keeps its place for when
            // the screen is bigger again)
            const p = saved[it.name];
            if (!p || (p[0] < cols && p[1] < rows)) {
                save[it.name] = [c, r];
                changed = true;
            }
        }
        // Forget files that are gone
        const now = Date.now();
        if (folderReady) {
            for (const name in save) {
                if (present[name] || (pending[name] && now - pending[name] < 60000)) continue;
                delete save[name];
                changed = true;
            }
        }
        // (and files on their way that have come)
        let left = false;
        const waiting = {};
        for (const name in pending) {
            if (!present[name] && now - pending[name] < 60000) {
                waiting[name] = pending[name];
                left = true;
            }
        }
        if (left || Object.keys(pending).length > 0) pending = waiting;
        cells = out;
        if (changed) DesktopFiles.setPositions(save);
        // and the selection
        const sel = {};
        for (const name in selected)
            if (present[name]) sel[name] = true;
        if (Object.keys(sel).length !== Object.keys(selected).length) selected = sel;
        if (current !== "" && !present[current]) current = "";
    }

    // Give files that are on their way a place, from a cell onwards
    function placeNew(names, cell) {
        const save = Object.assign({}, DesktopFiles.positions);
        const used = {};
        for (const it of items) {
            const p = cells[it.name];
            if (p) used[key(p.c, p.r)] = true;
        }
        const p = Object.assign({}, pending);
        const now = Date.now();
        for (const name of names) {
            if (name === "") continue;
            p[name] = now;
            if (!cell || itemNamed(name)) continue;
            const spot = nearestFree(cell.c, cell.r, used);
            used[key(spot.c, spot.r)] = true;
            save[name] = [spot.c, spot.r];
        }
        pending = p;
        DesktopFiles.setPositions(save);
    }

    // Move icons by a distance (a drag), each to the nearest free cell
    function moveIcons(names, dx, dy) {
        const moving = {};
        for (const n of names) moving[n] = true;
        const used = {};
        for (const it of items) {
            const p = cells[it.name];
            if (p && !moving[it.name]) used[key(p.c, p.r)] = true;
        }
        const save = Object.assign({}, DesktopFiles.positions);
        for (const n of names) {
            const p = cells[n];
            if (!p) continue;
            const c = Math.max(0, Math.min(cols - 1, Math.round((cellX(p.c) + dx - margin) / cellW)));
            const r = Math.max(0, Math.min(rows - 1, Math.round((cellY(p.r) + dy - margin) / cellH)));
            const spot = nearestFree(c, r, used);
            used[key(spot.c, spot.r)] = true;
            save[n] = [spot.c, spot.r];
        }
        DesktopFiles.setPositions(save);
        relayout();
    }

    function sortByName() {
        DesktopFiles.setPositions({});
        relayout();
    }

    // Selection --------------------------------------------------------------

    function select(names) {
        const s = {};
        for (const n of names) s[n] = true;
        selected = s;
    }

    function toggle(name) {
        const s = Object.assign({}, selected);
        if (s[name]) delete s[name];
        else s[name] = true;
        selected = s;
    }

    function clearSelection() {
        if (Object.keys(selected).length > 0) selected = {};
    }

    function selectedItems() {
        return items.filter(it => selected[it.name]);
    }

    function selectedPaths() {
        return selectedItems().map(it => it.path);
    }

    // Shift+click: everything from the icon the keyboard is on to this one
    function selectRange(name) {
        const a = items.findIndex(it => it.name === current);
        const b = items.findIndex(it => it.name === name);
        if (a < 0 || b < 0) {
            select([name]);
            return;
        }
        const s = Object.assign({}, selected);
        for (let i = Math.min(a, b); i <= Math.max(a, b); i++) s[items[i].name] = true;
        selected = s;
    }

    // The icons a rectangle touches (dragging over the desktop)
    function bandSelect(x1, y1, x2, y2, base) {
        const s = Object.assign({}, base);
        const left = Math.min(x1, x2), right = Math.max(x1, x2);
        const top = Math.min(y1, y2), bottom = Math.max(y1, y2);
        for (const it of items) {
            const p = cells[it.name];
            if (!p) continue;
            const ix = cellX(p.c) + 6, iy = cellY(p.r) + 4;
            const iw = cellW - 12, ih = iconSize + 10 + lineHeight;
            if (ix < right && ix + iw > left && iy < bottom && iy + ih > top) s[it.name] = true;
        }
        selected = s;
    }

    // Arrow keys: to the nearest icon that way
    function moveCurrent(dc, dr, extend) {
        if (items.length === 0) return;
        keyNav = true;
        const from = cells[current];
        if (!from) {
            const first = items.find(it => cells[it.name]);
            if (first) { current = first.name; select([first.name]); }
            return;
        }
        let best = null, bestD = 0;
        for (const it of items) {
            const p = cells[it.name];
            if (!p || it.name === current) continue;
            const ddc = p.c - from.c, ddr = p.r - from.r;
            // only icons that way
            if (dc !== 0 && Math.sign(ddc) !== dc) continue;
            if (dr !== 0 && Math.sign(ddr) !== dr) continue;
            const along = dc !== 0 ? Math.abs(ddc) : Math.abs(ddr);
            const across = dc !== 0 ? Math.abs(ddr) : Math.abs(ddc);
            const d = along + across * 3;
            if (best === null || d < bestD) { best = it; bestD = d; }
        }
        if (!best) return;
        if (extend) {
            const s = Object.assign({}, selected);
            s[best.name] = true;
            selected = s;
        } else {
            select([best.name]);
        }
        current = best.name;
    }

    // Typing a letter: the next icon whose name starts with it
    function jumpTo(text) {
        keyNav = true;
        const t = text.toLowerCase();
        const order = items.filter(it => cells[it.name]);
        if (order.length === 0) return;
        let start = order.findIndex(it => it.name === current);
        for (let n = 1; n <= order.length; n++) {
            const it = order[(start + n + order.length) % order.length];
            if (it.name.toLowerCase().startsWith(t)) {
                select([it.name]);
                current = it.name;
                return;
            }
        }
    }

    // What you can do ----------------------------------------------------------

    function openItems(list) {
        DesktopFiles.open(list.map(it => it.path));
    }

    function trashSelected() {
        DesktopFiles.trash(selectedPaths());
    }

    function copySelected() {
        DesktopFiles.copy(selectedPaths());
    }

    function paste(cell) {
        DesktopFiles.readClipboard(clip => {
            if (clip.urls.length === 0) return;
            placeNew(clip.urls.map(u => DesktopFiles.baseName(DesktopFiles.pathOf(u))), cell);
            DesktopFiles.transfer(clip.cut ? "move" : "copy", clip.urls, DesktopFiles.dir);
            refreshSoon.restart();
        });
    }

    // (the Desktop folder may only now exist)
    Timer {
        id: refreshSoon
        interval: 1500
        onTriggered: if (folder.item) folder.item.refresh()
    }

    function renameItem(it) {
        if (!it) return;
        dialog.open({
            title: "Rename",
            label: "New name:",
            text: it.name,
            okText: "Rename",
            selectBase: !it.isDir,
            accept: (name, done) => {
                if (name === it.name) { done(""); return; }
                // it keeps its place
                const save = Object.assign({}, DesktopFiles.positions);
                if (save[it.name]) save[name] = save[it.name];
                const p = Object.assign({}, root.pending);
                p[name] = Date.now();
                root.pending = p;
                DesktopFiles.setPositions(save);
                DesktopFiles.rename(it.path, name, why => {
                    if (!why) {
                        root.select([name]);
                        root.current = name;
                    }
                    done(why);
                });
            }
        });
    }

    function newFolder(cell) {
        dialog.open({
            title: "New Folder",
            label: "Name:",
            text: DesktopFiles.uniqueName("New Folder", items.map(it => it.name)),
            okText: "Create",
            accept: (name, done) => {
                root.placeNew([name], cell);
                DesktopFiles.makeFolder(name, why => {
                    if (!why) {
                        root.select([name]);
                        root.current = name;
                        refreshSoon.restart();
                    }
                    done(why);
                });
            }
        });
    }

    function newTextFile(cell) {
        dialog.open({
            title: "New Text File",
            label: "Name:",
            text: DesktopFiles.uniqueName("Text File.txt", items.map(it => it.name)),
            okText: "Create",
            selectBase: true,
            accept: (name, done) => {
                root.placeNew([name], cell);
                DesktopFiles.makeFile(name, why => {
                    if (!why) {
                        root.select([name]);
                        root.current = name;
                        refreshSoon.restart();
                    }
                    done(why);
                });
            }
        });
    }

    // Menus ------------------------------------------------------------------

    function openItemMenu(x, y) {
        if (selectedItems().length === 0) return;
        DesktopFiles.checkPaste();
        menu.open(() => {
            const list = root.selectedItems();
            if (list.length === 0) return [];
            const one = list.length === 1 ? list[0] : null;
            const paths = list.map(it => it.path);
            const entries = [{ text: "Open", icon: "external-link", run: () => root.openItems(list) }];
            const mime = list[0].mime;
            if (list.every(it => it.mime === mime)) {
                const apps = DesktopFiles.appsFor(mime).slice(0, 12);
                if (apps.length > 0) {
                    entries.push({
                        text: "Open With",
                        icon: "app-window",
                        submenu: apps.map(e => ({ text: e.name, icon: e.icon, appIcon: true, run: () => DesktopFiles.openWith(e, paths) }))
                    });
                }
            }
            entries.push({ separator: true });
            entries.push({ text: "Copy", icon: "copy", run: () => DesktopFiles.copy(paths) });
            if (one) entries.push({ text: "Rename…", icon: "pencil", run: () => root.renameItem(one) });
            entries.push({ text: "Move to Trash", icon: "trash-2", run: () => DesktopFiles.trash(paths) });
            if (one) {
                entries.push({ separator: true });
                entries.push({ text: "Properties", icon: "info", run: () => DesktopFiles.properties(one.path) });
            }
            return entries;
        }, x, y);
    }

    function openDesktopMenu(x, y) {
        DesktopFiles.checkPaste();
        const cell = cellAt(x, y);
        menu.open(() => {
            const entries = [];
            if (root.showIcons) {
                entries.push({ text: "New Folder…", icon: "folder-plus", run: () => root.newFolder(cell) });
                entries.push({ text: "New Text File…", icon: "file-plus", run: () => root.newTextFile(cell) });
                entries.push({ text: "Paste", icon: "clipboard-paste", enabled: DesktopFiles.canPaste, run: () => root.paste(cell) });
                entries.push({ separator: true });
                entries.push({ text: "Sort Icons by Name", icon: "arrow-down-a-z", run: () => root.sortByName() });
                entries.push({ text: "Open Desktop Folder", icon: "folder-open", run: () => DesktopFiles.openFolder() });
                entries.push({ separator: true });
            }
            entries.push({ text: "Display Settings…", icon: "monitor", run: () => Ui.openSettings("displays") });
            entries.push({ text: "Desktop and Wallpaper…", icon: "wallpaper", run: () => Ui.openSettings("desktop") });
            return entries;
        }, x, y);
    }

    // The menu key: the menu of the selected icons, by the icon the
    // keyboard is on, or the desktop's
    function menuFromKeyboard() {
        const it = itemNamed(current);
        const p = it ? cells[it.name] : null;
        if (p && selected[it.name]) openItemMenu(cellX(p.c) + cellW / 2, cellY(p.r) + iconSize);
        else openDesktopMenu(width / 2, height / 3);
    }

    // Copy, move or link dropped files into a folder (the desktop, or a
    // folder on it), asking which first, as Plasma does. "can": what the
    // app they came from allows (apps from the launcher can't be moved)
    function askDrop(urls, dest, x, y, cell, can) {
        const names = urls.map(u => DesktopFiles.baseName(DesktopFiles.pathOf(u)));
        const go = how => {
            if (dest === DesktopFiles.dir) placeNew(names, cell);
            DesktopFiles.transfer(how, urls, dest);
            refreshSoon.restart();
        };
        const local = urls.every(u => DesktopFiles.pathOf(u) !== "");
        const allowed = can || (Qt.CopyAction | Qt.MoveAction | Qt.LinkAction);
        menu.open(() => {
            const entries = [
                { text: "Move Here", icon: "folder-input", enabled: local && (allowed & Qt.MoveAction) !== 0, run: () => go("move") },
                { text: "Copy Here", icon: "copy", enabled: (allowed & Qt.CopyAction) !== 0, run: () => go("copy") },
                { text: "Link Here", icon: "link", enabled: local && (allowed & Qt.LinkAction) !== 0, run: () => go("link") }
            ];
            // a picture dropped on the desktop can be the wallpaper
            const path = urls.length === 1 ? DesktopFiles.pathOf(urls[0]) : "";
            if (dest === DesktopFiles.dir && path !== "" && DesktopFiles.mimeOf(DesktopFiles.baseName(path), false).startsWith("image/")) {
                entries.push({ separator: true });
                entries.push({ text: "Set as Wallpaper", icon: "wallpaper", run: () => Settings.wallpaper = path });
            }
            entries.push({ separator: true });
            entries.push({ text: "Cancel", icon: "x", run: () => {} });
            return entries;
        }, x, y);
    }

    // Dragging icons -----------------------------------------------------------

    Item {
        id: dragProxy
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction | Qt.LinkAction
        Drag.proposedAction: Qt.MoveAction
        Drag.onDragFinished: root.endDrag()
    }

    function startDrag(name, x, y) {
        if (!selected[name]) select([name]);
        const list = selectedItems();
        if (list.length === 0) return;
        dragNames = list.map(it => it.name);
        dragFrom = Qt.point(x, y);
        dragProxy.Drag.mimeData = { "text/uri-list": list.map(it => DesktopFiles.fileUrl(it.path)).join("\r\n") + "\r\n" };
        dragProxy.Drag.imageSource = Icons.find(list[0].icon) || Icons.find("unknown");
        dragProxy.Drag.imageSourceSize = Qt.size(iconSize, iconSize);
        dragProxy.Drag.hotSpot = Qt.point(iconSize / 2, iconSize / 2);
        dragging = true;
        dragProxy.Drag.active = true;
    }

    property bool droppedHere: false

    function endDrag() {
        dragProxy.Drag.active = false;
        dragging = false;
        dragNames = [];
        dropTarget = "";
        if (droppedHere) keysAfterDrop.restart();
        droppedHere = false;
    }

    // A folder icon under a drag (not one of those being dragged)
    function folderAt(x, y) {
        const it = itemAt(x, y);
        if (!it || !it.isDir || dragNames.indexOf(it.name) >= 0) return "";
        return it.name;
    }

    DropArea {
        anchors.fill: parent
        enabled: root.showIcons
        keys: ["text/uri-list"]
        onPositionChanged: drag => root.dropTarget = root.folderAt(drag.x, drag.y)
        onExited: root.dropTarget = ""
        onDropped: drop => {
            const x = drop.x, y = drop.y;
            const target = root.folderAt(x, y);
            root.dropTarget = "";
            if (root.dragging) {
                // icons dragged from here
                const names = root.dragNames.slice();
                drop.accept(Qt.MoveAction);
                root.droppedHere = true;
                if (target !== "") {
                    const urls = names.map(n => root.itemNamed(n)).filter(it => it).map(it => DesktopFiles.fileUrl(it.path));
                    root.askDrop(urls, root.itemNamed(target).path, x, y, null);
                } else {
                    root.moveIcons(names, x - root.dragFrom.x, y - root.dragFrom.y);
                }
                return;
            }
            const urls = (drop.urls || []).map(u => String(u));
            if (urls.length === 0) return;
            const can = drop.supportedActions;
            drop.accept(Qt.CopyAction);
            const dest = target !== "" ? root.itemNamed(target).path : DesktopFiles.dir;
            root.askDrop(urls, dest, x, y, target === "" ? root.cellAt(x, y) : null, can);
        }
    }

    // The keyboard -------------------------------------------------------------

    Item {
        id: keys
        focus: true

        Keys.onPressed: event => {
            const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
            const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
            const one = root.selectedItems();
            if (!root.showIcons) return;
            if (event.key === Qt.Key_Delete) root.trashSelected();
            else if (event.key === Qt.Key_F2) root.renameItem(one.length === 1 ? one[0] : root.itemNamed(root.current));
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.openItems(one);
            else if (ctrl && event.key === Qt.Key_A) root.select(root.items.map(it => it.name));
            else if (ctrl && event.key === Qt.Key_C) root.copySelected();
            else if (ctrl && event.key === Qt.Key_V) root.paste(null);
            else if (event.key === Qt.Key_Escape) root.clearSelection();
            else if (event.key === Qt.Key_Menu) root.menuFromKeyboard();
            else if (event.key === Qt.Key_Left) root.moveCurrent(-1, 0, shift);
            else if (event.key === Qt.Key_Right) root.moveCurrent(1, 0, shift);
            else if (event.key === Qt.Key_Up) root.moveCurrent(0, -1, shift);
            else if (event.key === Qt.Key_Down) root.moveCurrent(0, 1, shift);
            else if (!ctrl && event.text !== "" && /^\S$/.test(event.text)) root.jumpTo(event.text);
            else return;
            event.accepted = true;
        }
    }

    // The desktop takes the keyboard when you click it, and gives it back
    // when you go to a window. (It can't just be able to take it: on
    // Hyprland it would then take it each time the pointer passed over the
    // desktop.) The wallpaper window asks for it as wantKeys says: briefly
    // all of it (keysKick), which gives it the keyboard there and then, and
    // then as any window would.
    property bool wantKeys: false
    property bool keysKick: false
    readonly property bool windowActive: Window.active
    readonly property bool hasKeys: windowActive && keys.activeFocus

    onWindowActiveChanged: {
        if (windowActive) {
            keysTimeout.stop();
        } else if (wantKeys) {
            wantKeys = false;
            keysKick = false;
        }
    }

    // (only after a click: taking all of the keyboard lets go of the mouse
    // buttons, which would end a drag)
    function takeKeys() {
        keys.forceActiveFocus();
        if (windowActive || menu.shown || dialog.shown || !showIcons) return;
        wantKeys = true;
        keysKick = true;
        kick.restart();
        keysTimeout.restart();
    }

    Timer {
        id: kick
        interval: 60
        onTriggered: root.keysKick = false
    }

    // (it never came)
    Timer {
        id: keysTimeout
        interval: 800
        onTriggered: if (!root.windowActive) { root.wantKeys = false; root.keysKick = false; }
    }

    // After icons were dropped here
    Timer {
        id: keysAfterDrop
        interval: 50
        onTriggered: root.takeKeys()
    }

    // The desktop itself: drag to select, right-click for its menu ----------------

    MouseArea {
        id: background

        property real startX: 0
        property real startY: 0
        property bool banding: false
        property var base: ({})

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onPressed: mouse => {
            root.keyNav = false;
            const add = (mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) !== 0;
            if (mouse.button === Qt.RightButton) {
                if (!add) root.clearSelection();
                root.openDesktopMenu(mouse.x, mouse.y);
                return;
            }
            if (!add) root.clearSelection();
            base = Object.assign({}, root.selected);
            startX = mouse.x;
            startY = mouse.y;
            banding = root.showIcons;
        }
        onPositionChanged: mouse => {
            if (!banding) return;
            band.x = Math.min(startX, mouse.x);
            band.y = Math.min(startY, mouse.y);
            band.width = Math.abs(mouse.x - startX);
            band.height = Math.abs(mouse.y - startY);
            root.bandSelect(startX, startY, mouse.x, mouse.y, base);
        }
        onReleased: mouse => {
            banding = false;
            if (mouse.button === Qt.LeftButton) root.takeKeys();
        }
        onCanceled: banding = false
    }

    Repeater {
        model: root.showIcons ? root.items : []

        DesktopIcon {
            required property var modelData
            item: modelData
            desktop: root
        }
    }

    Rectangle {
        id: band
        readonly property var look: [visible, x, y, width, height]
        onLookChanged: root.changed()
        visible: background.banding && width > 2 && height > 2
        color: Theme.alpha(Theme.accent, 0.18)
        border.width: 1
        border.color: Theme.accent
        radius: 2
    }

    DesktopMenu {
        id: menu
        screen: root.screen
    }

    NameDialog {
        id: dialog
        screen: root.screen
    }
}
