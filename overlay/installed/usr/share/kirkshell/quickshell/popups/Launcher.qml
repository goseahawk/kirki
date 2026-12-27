import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.services
import "../services/words.js" as Words

// The application launcher: search first, then your favorite apps and your
// recent files (or folders); "All Apps" lists every app, by category.
// Searching finds apps, Kirkshell Settings pages, folders, recent files,
// other files (when the KDE file index runs), sums, web addresses, and runs
// the text as a command. Apps can be dragged to the panel to pin them there.
PanelPopup {
    id: root

    popupName: "launcher"
    wantsKeyboard: true
    popupWidth: 640
    // (taller for two rows of favorites with long names)
    popupHeight: Math.min(620 + Math.max(0, favoritesView.cellHeight * favoritesView.shownRows - 184),
                          (targetScreen ? targetScreen.height : 900) - Settings.panelHeight - 40)
    radius: Theme.hugeRadius

    property string query: ""
    property string view: "home"         // "home" or "all"
    property string category: ""         // in "all": "" for every app, or a category
    property string lower: "recent"      // under the favorites: "recent" files or "places"
    property string part: "grid"         // on "home", where the arrow keys are: "grid" or "list"
    property var fileResults: []
    readonly property int columns: 6

    readonly property var favorites: {
        Apps.revision;
        return Settings.favorites.map(id => Apps.resolve(id)).filter(e => e);
    }

    readonly property var categories: {
        const list = [{ key: "", name: "All" }];
        for (const c of Apps.categories)
            if (Apps.inCategory(c.name).length > 0) list.push({ key: c.name, name: c.name });
        if (Apps.inCategory("Lost & Found").length > 0) list.push({ key: "Lost & Found", name: "Other" });
        return list;
    }

    readonly property var shownApps: category === "" ? Apps.all : Apps.inCategory(category)

    // Under the favorites: recent files, or folders
    readonly property var lowerRows: {
        if (lower === "places") {
            return User.places.map(p => ({
                name: p.name, sub: p.url.startsWith("/") ? p.url.replace(User.home, "~") : "", icon: p.icon, fallbackIcon: "folder",
                run: () => User.openPlace(p.url)
            }));
        }
        return RecentFiles.files.slice(0, 4).map(f => ({
            name: f.name, sub: f.folder + " · " + RecentFiles.when(f.time), icon: f.icon, fallbackIcon: f.fallbackIcon,
            run: () => RecentFiles.open(f.path)
        }));
    }

    // Search results: a sum first, then apps, Settings pages, folders, recent
    // files and other files, web addresses, and running the text as a command
    readonly property var results: {
        const q = query.trim();
        if (q === "") return [];
        const lq = q.toLowerCase();
        const list = Apps.search(q).map(e => ({
            kind: "App", entry: e, name: e.name,
            sub: e.genericName || e.comment || "", icon: e.icon,
            run: () => Apps.launch(e)
        }));

        const calc = Words.sum(q, Qt.locale().decimalPoint);
        if (calc !== null) {
            list.unshift({
                kind: "Sum", name: calc, sub: "Press Enter to copy " + calc, icon: "accessories-calculator",
                run: () => Quickshell.execDetached(["wl-copy", "--", calc])
            });
        }

        if (q.length >= 2) {
            // (a page whose name starts with the words typed goes first,
            // unless an app's does too)
            const pages = Ui.findSettings(q).slice(0, 4).map(p => ({
                kind: "Setting", name: p.name, sub: "Kirkshell Settings", icon: p.icon, tile: true,
                run: () => Ui.openSettings(p.id)
            }));
            const starts = r => r.name.toLowerCase().startsWith(lq);
            if (pages.some(starts) && !list.some(starts)) {
                list.unshift(...pages.filter(starts));
                list.push(...pages.filter(p => !starts(p)));
            } else {
                list.push(...pages);
            }
            for (const p of User.places.filter(p => p.name.toLowerCase().indexOf(lq) >= 0)) {
                const url = p.url;
                list.push({ kind: "Folder", name: p.name, sub: url.startsWith("/") ? url.replace(User.home, "~") : "", icon: p.icon,
                            run: () => User.openPlace(url) });
            }
        }

        const shown = {};
        for (const f of RecentFiles.files.filter(f => f.name.toLowerCase().indexOf(lq) >= 0).slice(0, 4)) {
            const path = f.path;
            shown[path] = true;
            list.push({ kind: "Recent file", name: f.name, sub: f.folder + " · " + RecentFiles.when(f.time), icon: f.icon,
                        fallbackIcon: f.fallbackIcon, run: () => RecentFiles.open(path) });
        }
        for (const f of fileResults) {
            if (shown[f]) continue;
            list.push({ kind: "File", name: f.split("/").pop(), sub: f.replace(User.home, "~"), icon: RecentFiles.iconFor(f, ""),
                        run: () => RecentFiles.open(f) });
        }

        const path = q.startsWith("~") ? User.home + q.slice(1) : q;
        if (path.startsWith("/")) {
            list.push({ kind: "Location", name: "Open " + path, sub: "", icon: "folder-open", tile: true,
                        run: () => Quickshell.execDetached(["xdg-open", path]) });
        } else if (/^(https?:\/\/)\S+$/.test(q) || /^[\w-]+(\.[\w-]+)+(\/\S*)?$/.test(q) && !/\s/.test(q) && !/^\d+(\.\d+)*$/.test(q)) {
            const url = q.startsWith("http") ? q : "https://" + q;
            list.push({ kind: "Location", name: "Open " + url, sub: "In your web browser", icon: "globe", tile: true,
                        run: () => Quickshell.execDetached(["xdg-open", url]) });
        }

        list.push({ kind: "Command", name: "Run “" + q + "”", sub: "Runs the command", icon: "terminal", tile: true,
                    run: () => Quickshell.execDetached(["sh", "-c", q]) });
        return list;
    }

    function launchCurrent() {
        if (query !== "") {
            const r = results[Math.max(0, resultsView.currentIndex)];
            if (r) { Ui.close(); r.run(); }
        } else if (view === "all") {
            const e = shownApps[appsView.currentIndex];
            if (e) { Ui.close(); Apps.launch(e); }
        } else if (part === "list") {
            const r = lowerRows[lowerView.currentIndex];
            if (r) { Ui.close(); r.run(); }
        } else {
            const e = favorites[favoritesView.currentIndex];
            if (e) { Ui.close(); Apps.launch(e); }
        }
    }

    // Up and down in a list; false at either end
    function stepList(v, d) {
        const i = v.currentIndex < 0 ? (d > 0 ? 0 : -1) : v.currentIndex + d;
        if (i < 0 || i >= v.count) return false;
        v.currentIndex = i;
        v.positionViewAtIndex(i, ListView.Contain);
        return true;
    }

    function handleKey(event) {
        const k = event.key;
        if (k === Qt.Key_Return || k === Qt.Key_Enter) {
            launchCurrent();
            event.accepted = true;
            return;
        }
        if (query !== "" || view === "all") {
            const v = query !== "" ? resultsView : appsView;
            if (k === Qt.Key_Down) stepList(v, 1);
            else if (k === Qt.Key_Up) stepList(v, -1);
            else if (k === Qt.Key_PageDown) { v.currentIndex = Math.min(v.count - 1, v.currentIndex + 8); v.positionViewAtIndex(v.currentIndex, ListView.Contain); }
            else if (k === Qt.Key_PageUp) { v.currentIndex = Math.max(0, v.currentIndex - 8); v.positionViewAtIndex(v.currentIndex, ListView.Contain); }
            else return;
            event.accepted = true;
            return;
        }
        if (part === "list") {
            if (k === Qt.Key_Down) stepList(lowerView, 1);
            else if (k === Qt.Key_Up) {
                if (!stepList(lowerView, -1)) {
                    lowerView.currentIndex = -1;
                    part = "grid";
                    favoritesView.currentIndex = Math.max(0, favorites.length - 1);
                }
            } else if (k === Qt.Key_Tab) {
                part = "grid";
                lowerView.currentIndex = -1;
                favoritesView.currentIndex = 0;
            } else return;
            event.accepted = true;
            return;
        }
        const n = favorites.length;
        let i = favoritesView.currentIndex;
        if (k === Qt.Key_Right) i = Math.min(n - 1, i + 1);
        else if (k === Qt.Key_Left) i = Math.max(0, i - 1);
        else if (k === Qt.Key_Up) i = i < 0 ? 0 : Math.max(i % columns, i - columns);
        else if (k === Qt.Key_Down || k === Qt.Key_Tab) {
            if (k === Qt.Key_Down && i >= 0 && i + columns < n) i = i + columns;
            else if (k === Qt.Key_Down && i < 0 && n > 0) i = 0;
            else if (lowerView.count > 0) {
                favoritesView.currentIndex = -1;
                part = "list";
                lowerView.currentIndex = 0;
                event.accepted = true;
                return;
            }
        } else return;
        favoritesView.currentIndex = i;
        favoritesView.positionViewAtIndex(i, GridView.Contain);
        event.accepted = true;
    }

    function appMenu(entry) {
        const list = [];
        for (const a of entry.actions) {
            const action = a;
            list.push({ text: action.name, icon: action.icon, appIcon: !Icons.isLine(action.icon),
                        run: () => { Ui.close(); action.execute(); } });
        }
        if (list.length > 0) list.push({ separator: true });
        const fav = Apps.isFavorite(entry);
        list.push({ text: fav ? "Remove from Favorites" : "Add to Favorites", icon: fav ? "star-off" : "star",
                    run: () => Apps.toggleFavorite(entry) });
        const pinned = Apps.isPinned(entry);
        list.push({ text: pinned ? "Unpin from Panel" : "Pin to Panel", icon: pinned ? "pin-off" : "pin",
                    run: () => Apps.togglePinned(entry) });
        return list;
    }

    function showAppMenu(entry, item, x, y) {
        const p = item.mapToItem(menu, x, y);
        menu.open(appMenu(entry), p.x, p.y);
    }

    onOpened: {
        search.text = "";
        view = "home";
        category = "";
        part = "grid";
        favoritesView.currentIndex = -1;
        lowerView.currentIndex = -1;
        appsView.currentIndex = -1;
        menu.close();
        pointer.forget();
        search.forceFocus();
    }

    PointerWatch { id: pointer }

    // While an app is dragged out, only that one is lit
    Connections {
        target: Ui
        function onDraggedAppChanged() {
            if (Ui.draggedApp === null) return;
            for (const v of [favoritesView, lowerView, appsView, resultsView]) v.currentIndex = -1;
        }
    }

    // The results as the list has them, by what a row shows. As more is typed,
    // the rows that are the same stay, and only the others are made: no row's
    // words change, and the first, which has less room for them (it is
    // selected), is another one than further down. Qt 6.12 draws words that
    // change less sharp than new ones. (Changed in place, so that a row on its
    // way out keeps what it shows.)
    readonly property var shown: ({ rows: {} })
    // What was typed for them
    property string shownFor: ""

    onResultsChanged: {
        const rows = {};
        results.forEach((r, i) => {
            let key = [i > 0, r.kind, r.entry ? r.entry.id : r.icon, r.name, r.sub].join("\n");
            while (rows[key]) key += "\n";
            rows[key] = r;
        });
        shown.rows = rows;
        // The first one is selected, unless you went to another one since the
        // last letter (files are found a little later)
        const typed = shownFor !== query;
        const first = typed || resultsView.currentIndex <= 0;
        shownFor = query;
        resultRows.values = Object.keys(rows);
        if (first) resultsView.currentIndex = 0;
        if (typed) resultsView.positionViewAtBeginning();
    }

    onQueryChanged: {
        fileResults = [];
        if (query.trim().length >= 3) fileSearchTimer.restart();
        else fileSearchTimer.stop();
    }

    // Files, from Baloo (the KDE file index), when it is running
    Timer {
        id: fileSearchTimer
        interval: 300
        onTriggered: {
            fileSearch.running = false;
            fileSearch.command = ["baloosearch6", "-l", "6", root.query.trim()];
            fileSearch.running = true;
        }
    }

    Process {
        id: fileSearch
        stdout: StdioCollector {
            onStreamFinished: {
                const files = text.split("\n").map(s => s.trim()).filter(s => s.startsWith("/"));
                root.fileResults = files.slice(0, 6);
            }
        }
    }

    FontMetrics {
        id: nameMetrics
        font.family: Theme.fontFamily
        font.pointSize: Theme.smallFontSize
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        anchors.bottomMargin: 12
        spacing: 14

        KTextField {
            id: search
            Layout.fillWidth: true
            implicitHeight: 44
            radius: 22
            icon: "search"
            placeholder: "Search apps, files and settings"
            onTextChanged: root.query = text
            onKeyPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    if (search.text !== "") search.text = "";
                    else if (root.view === "all") root.view = "home";
                    else Ui.close();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Backspace && search.text === "" && root.view === "all") {
                    root.view = "home";
                    event.accepted = true;
                } else {
                    root.handleKey(event);
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Favorites, and recent files or folders
            ColumnLayout {
                anchors.fill: parent
                visible: root.query === "" && root.view === "home"
                spacing: 6

                SectionHeader {
                    title: "Favorites"

                    PillButton {
                        text: "All Apps"
                        arrow: true
                        onClicked: { root.view = "all"; search.forceFocus(); }
                    }
                }

                GridView {
                    id: favoritesView

                    readonly property int shownRows: Math.max(1, Math.min(2, Math.ceil(count / root.columns)))
                    readonly property int nameWidth: cellWidth - 10
                    // (two lines for all of them if one has a long name)
                    readonly property int nameLines: root.favorites.some(e => nameMetrics.advanceWidth(e.name) > nameWidth) ? 2 : 1

                    Layout.fillWidth: true
                    Layout.preferredHeight: cellHeight * shownRows
                    clip: true
                    cellWidth: Math.floor(width / root.columns)
                    cellHeight: (nameLines > 1 ? 70 : 77) + Math.ceil(nameMetrics.height) * nameLines
                    model: root.favorites
                    currentIndex: -1
                    boundsBehavior: Flickable.StopAtBounds
                    // (the mouse drags apps out instead of scrolling)
                    acceptedButtons: Qt.NoButton
                    keyNavigationEnabled: false

                    delegate: Item {
                        id: fav
                        required property var modelData
                        required property int index
                        width: favoritesView.cellWidth
                        height: favoritesView.cellHeight

                        HoverRect {
                            anchors.fill: parent
                            anchors.margins: 3
                            radius: Theme.cardRadius
                            hovered: favoritesView.currentIndex === fav.index && root.part === "grid"
                            pressed: favMouse.pressed
                        }

                        Column {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: favoritesView.nameLines > 1 ? 12 : 15
                            spacing: 7

                            KIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                name: fav.modelData.icon
                                fallback: "application-x-executable"
                                implicitSize: 40
                                scale: favMouse.pressed ? 0.92 : 1
                                Behavior on scale { NumberAnimation { duration: 80 } }
                            }
                            KText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: favoritesView.nameWidth
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                text: fav.modelData.name
                                font.pointSize: Theme.smallFontSize
                            }
                        }

                        MouseArea {
                            id: favMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            drag.target: favDrag
                            onEntered: point()
                            onPositionChanged: point()
                            function point() {
                                if (Ui.draggedApp !== null || !pointer.moves(this)) return;
                                root.part = "grid";
                                lowerView.currentIndex = -1;
                                favoritesView.currentIndex = fav.index;
                            }
                            onClicked: m => {
                                if (m.button === Qt.RightButton) {
                                    root.showAppMenu(fav.modelData, fav, m.x, m.y);
                                } else {
                                    Ui.close();
                                    Apps.launch(fav.modelData);
                                }
                            }
                        }

                        AppDrag {
                            id: favDrag
                            entry: fav.modelData
                            dragging: favMouse.drag.active
                        }
                    }

                    KText {
                        anchors.centerIn: parent
                        visible: favoritesView.count === 0
                        text: "Right-click an app in All Apps to add it here"
                        color: Theme.textMuted
                    }
                }

                SectionHeader {
                    Layout.topMargin: 8
                    title: root.lower === "recent" ? "Recent Files" : "Folders"

                    PillButton {
                        text: "Recent Files"
                        checked: root.lower === "recent"
                        onClicked: { root.lower = "recent"; search.forceFocus(); }
                    }
                    PillButton {
                        text: "Folders"
                        checked: root.lower === "places"
                        onClicked: { root.lower = "places"; search.forceFocus(); }
                    }
                }

                ListView {
                    id: lowerView
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: root.lowerRows
                    currentIndex: -1
                    boundsBehavior: Flickable.StopAtBounds
                    acceptedButtons: Qt.NoButton
                    keyNavigationEnabled: false

                    delegate: ResultRow {
                        required property var modelData
                        required property int index
                        width: lowerView.width
                        name: modelData.name
                        sub: modelData.sub
                        icon: modelData.icon
                        fallbackIcon: modelData.fallbackIcon || ""
                        selected: lowerView.currentIndex === index && root.part === "list"
                        view: lowerView
                        onPointed: {
                            root.part = "list";
                            favoritesView.currentIndex = -1;
                            lowerView.currentIndex = index;
                        }
                        onActivated: { Ui.close(); modelData.run(); }
                    }

                    KText {
                        anchors.centerIn: parent
                        visible: lowerView.count === 0
                        text: root.lower === "recent" ? "Files you open show up here" : ""
                        color: Theme.textMuted
                    }
                }
            }

            // All Apps, by category
            ColumnLayout {
                anchors.fill: parent
                visible: root.query === "" && root.view === "all"
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    PillButton {
                        text: "Back"
                        icon: "chevron-left"
                        onClicked: { root.view = "home"; search.forceFocus(); }
                    }

                    KText {
                        Layout.fillWidth: true
                        text: "All Apps"
                        font.pointSize: Theme.fontSize + 1
                        font.weight: Font.DemiBold
                    }
                }

                ListView {
                    id: chips
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    orientation: ListView.Horizontal
                    spacing: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.categories

                    delegate: PillButton {
                        required property var modelData
                        text: modelData.name
                        checked: root.category === modelData.key
                        onClicked: {
                            root.category = modelData.key;
                            appsView.currentIndex = -1;
                            appsView.positionViewAtBeginning();
                            search.forceFocus();
                        }
                    }

                    WheelHandler {
                        onWheel: event => chips.flick(event.angleDelta.y * 8, 0)
                    }
                }

                ListView {
                    id: appsView
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: root.shownApps
                    currentIndex: -1
                    boundsBehavior: Flickable.StopAtBounds
                    acceptedButtons: Qt.NoButton
                    keyNavigationEnabled: false
                    highlightMoveDuration: 0

                    delegate: ResultRow {
                        required property var modelData
                        required property int index
                        width: appsView.width
                        entry: modelData
                        compact: true
                        name: modelData.name
                        sub: modelData.genericName || ""
                        icon: modelData.icon
                        selected: appsView.currentIndex === index
                        view: appsView
                        onPointed: appsView.currentIndex = index
                        onActivated: { Ui.close(); Apps.launch(modelData); }
                        onMenuRequested: (item, x, y) => root.showAppMenu(modelData, item, x, y)
                    }
                }
            }

            // Search results
            ListView {
                id: resultsView
                anchors.fill: parent
                visible: root.query !== ""
                clip: true
                model: ScriptModel { id: resultRows }
                currentIndex: 0
                boundsBehavior: Flickable.StopAtBounds
                acceptedButtons: Qt.NoButton
                keyNavigationEnabled: false

                delegate: ResultRow {
                    required property string modelData
                    required property int index
                    readonly property var result: root.shown.rows[modelData]
                    width: resultsView.width
                    entry: result.entry || null
                    name: result.name
                    sub: result.sub
                    kind: result.kind
                    icon: result.icon
                    tile: result.tile === true
                    fallbackIcon: result.fallbackIcon || ""
                    selected: resultsView.currentIndex === index
                    view: resultsView
                    onPointed: resultsView.currentIndex = index
                    onActivated: { const r = result; Ui.close(); r.run(); }
                    onMenuRequested: (item, x, y) => { if (result.entry) root.showAppMenu(result.entry, item, x, y); }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.line
        }

        // You, and Lock and Power
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            // Your picture, or the first letter of your name
            Item {
                implicitWidth: 34
                implicitHeight: 34

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: Theme.accentFill

                    KText {
                        anchors.centerIn: parent
                        text: User.name.charAt(0).toUpperCase()
                        color: Theme.accentText
                        font.pointSize: Theme.fontSize + 3
                        font.weight: Font.Bold
                    }
                }

                ClippingRectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "transparent"
                    visible: avatar.status === Image.Ready

                    Image {
                        id: avatar
                        anchors.fill: parent
                        source: User.avatarUrl
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(68, 68)
                        asynchronous: true
                    }
                }
            }

            KText {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: User.name
                font.weight: Font.Medium
            }

            IconButton {
                icon: "lock"
                iconSize: 18
                tooltip: "Lock"
                onClicked: { Ui.close(); Session.lock(); }
            }
            IconButton {
                id: power
                icon: "power"
                iconSize: 18
                tooltip: "Sleep, restart, shut down or log out"
                onClicked: {
                    const p = power.mapToItem(menu, 0, 0);
                    menu.open([
                        { text: "Sleep", icon: "moon", run: () => { Ui.close(); Session.suspend(); } },
                        { text: "Restart", icon: "rotate-cw", run: () => Session.showLogout("reboot") },
                        { text: "Shut Down", icon: "power", run: () => Session.showLogout("shutdown") },
                        { separator: true },
                        { text: "Log Out", icon: "log-out", run: () => Session.showLogout("logout") }
                    ], p.x - 200, p.y - 170);
                }
            }
        }
    }

    ContextMenu {
        id: menu
        onShownChanged: if (!shown) search.forceFocus()
    }

    // A heading over a part of the launcher, with buttons on the right
    component SectionHeader: RowLayout {
        id: header
        property string title: ""
        default property alias buttons: extra.data

        Layout.fillWidth: true
        Layout.preferredHeight: 30
        spacing: 6

        KText {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            text: header.title
            font.weight: Font.DemiBold
        }

        Row {
            id: extra
            spacing: 6
            Layout.alignment: Qt.AlignVCenter
        }
    }

    // One row of a list: an app, a file, a search result
    component ResultRow: Item {
        id: row

        // The app (rows for apps can be dragged out, to the panel)
        property var entry: null
        property string name: ""
        property string sub: ""
        property string kind: ""
        property string icon: ""
        property string fallbackIcon: ""
        // Kirkshell's own (a settings page, a command): its line icon is
        // shown on the accent color
        property bool tile: false
        property bool compact: false
        property bool selected: false
        // The list it is in
        property var view: null

        signal activated
        // The pointer moved onto it, or the list scrolled under the pointer
        signal pointed
        signal menuRequested(var item, real x, real y)

        height: compact ? 42 : 50

        HoverRect {
            anchors.fill: parent
            hovered: row.selected
            pressed: rowMouse.pressed
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 12
            spacing: 12

            Loader {
                Layout.preferredWidth: row.compact ? 26 : 30
                Layout.preferredHeight: row.compact ? 26 : 30
                sourceComponent: row.tile ? tile : picture

                Component {
                    id: picture

                    KIcon {
                        name: row.icon
                        fallback: row.fallbackIcon !== "" ? row.fallbackIcon : "application-x-executable"
                        implicitSize: row.compact ? 26 : 30
                    }
                }
                Component {
                    id: tile

                    Rectangle {
                        radius: 8
                        color: Theme.accentFill

                        LineIcon {
                            anchors.centerIn: parent
                            name: row.icon
                            size: 16
                            color: Theme.accentText
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                KText {
                    text: row.name
                    Layout.fillWidth: true
                }
                KText {
                    visible: row.sub !== ""
                    text: row.sub
                    color: Theme.textMuted
                    font.pointSize: Theme.smallFontSize
                    Layout.fillWidth: true
                }
            }

            KText {
                visible: row.kind !== "" && row.selected
                text: row.kind
                color: Theme.textMuted
                font.pointSize: Theme.smallFontSize
            }
        }

        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            drag.target: row.entry ? rowDrag : null
            onEntered: point()
            onPositionChanged: point()
            // (rows a dragged app passes over stay as they are)
            function point() {
                if (pointer.moves(this) || row.view && row.view.moving) {
                    if (Ui.draggedApp === null) row.pointed();
                }
            }
            onClicked: m => {
                if (m.button === Qt.RightButton) row.menuRequested(row, m.x, m.y);
                else row.activated();
            }
        }

        AppDrag {
            id: rowDrag
            entry: row.entry
            dragging: rowMouse.drag.active
        }
    }

    // Dragging an app out of the launcher: drop it on the panel to pin it
    // there (or its desktop file into a file manager). The launcher closes
    // once it has been dropped.
    component AppDrag: Item {
        id: dragItem

        property var entry: null
        property bool dragging: false

        width: 1
        height: 1
        Drag.active: dragging && entry !== null
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.LinkAction
        Drag.proposedAction: Qt.CopyAction
        Drag.imageSource: entry ? Icons.find(entry.icon) || Icons.find("application-x-executable") : ""
        Drag.imageSourceSize: Qt.size(48, 48)
        Drag.hotSpot: Qt.point(24, 24)
        Drag.mimeData: {
            if (!entry) return {};
            const data = { "text/plain": entry.name };
            const file = Apps.fileOf(entry);
            if (file !== "") data["text/uri-list"] = "file://" + encodeURI(file) + "\r\n";
            return data;
        }
        Drag.onActiveChanged: Ui.draggedApp = Drag.active ? entry : null
        Drag.onDragFinished: action => {
            x = 0;
            y = 0;
            if (action !== Qt.IgnoreAction) Ui.close();
        }
    }
}
