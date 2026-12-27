import QtQuick
import Qt.labs.folderlistmodel
import Quickshell.Io
import qs.services

// The files in the Desktop folder, kept up to date as they come and go:
// items [{ name, path, isDir, mime, icon, modified }], folders first, then
// by name. `ready` once the folder has been read.
Item {
    id: root

    property var items: []
    property bool ready: false
    // (the folder is there: Qt's folder model shows the current folder
    // instead of one that is missing)
    property bool exists: false

    // Look again for the folder (it may only now have been made)
    function refresh() {
        if (!check.running) check.running = true;
    }

    Component.onCompleted: if (User.dirsLoaded) refresh()

    Connections {
        target: User
        function onDirsLoadedChanged() { root.refresh(); }
    }

    Connections {
        target: DesktopFiles
        function onDirChanged() { root.refresh(); }
        function onMimeRevisionChanged() { rebuildLater.restart(); }
    }

    Process {
        id: check
        command: ["test", "-d", DesktopFiles.dir]
        onExited: code => root.exists = code === 0
    }

    // (while it is missing: this tells when it is made)
    FileView {
        path: User.dirsLoaded && !root.exists ? DesktopFiles.dir : ""
        preload: false
        printErrors: false
        watchChanges: true
        onFileChanged: root.refresh()
    }

    function rebuild() {
        const m = loader.item;
        // (only ever the Desktop folder)
        if (!m || DesktopFiles.pathOf(String(m.folder)) !== DesktopFiles.dir) {
            items = [];
            ready = false;
            return;
        }
        const list = [];
        for (let i = 0; i < m.count; i++) {
            const name = m.get(i, "fileName");
            const isDir = m.get(i, "fileIsDir") === true;
            const mime = DesktopFiles.mimeOf(name, isDir);
            list.push({
                name: name,
                path: m.get(i, "filePath"),
                isDir: isDir,
                mime: mime,
                icon: DesktopFiles.iconOf(mime),
                modified: String(m.get(i, "fileModified"))
            });
        }
        items = list;
        ready = m.status === FolderListModel.Ready;
        // (it may have been deleted)
        if (list.length === 0) refresh();
    }

    Timer {
        id: rebuildLater
        interval: 30
        onTriggered: root.rebuild()
    }

    Loader {
        id: loader
        active: User.dirsLoaded && root.exists
        onLoaded: rebuildLater.restart()
        onActiveChanged: rebuildLater.restart()

        sourceComponent: FolderListModel {
            folder: DesktopFiles.dirUrl
            showDirsFirst: true
            showDotAndDotDot: false
            showHidden: false
            sortField: FolderListModel.Name
            sortCaseSensitive: false
            onCountChanged: rebuildLater.restart()
            onStatusChanged: rebuildLater.restart()
            onFolderChanged: rebuildLater.restart()
            onRowsInserted: rebuildLater.restart()
            onRowsRemoved: rebuildLater.restart()
            onDataChanged: rebuildLater.restart()
            onModelReset: rebuildLater.restart()
            onLayoutChanged: rebuildLater.restart()
        }
    }
}
