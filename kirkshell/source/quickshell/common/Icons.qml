pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "lineicons.js" as LineIcons

// Finds the picture for the name of an icon, in the icon theme.
//
// Kirkshell's own icons are Conflux (services/IconTheme.qml). Its folders in
// the accent color are taken right from their files, as the shell itself only
// gets a new icon theme some seconds later (qt6ct).
Singleton {
    id: root

    // The folder with your icon themes, and Conflux's in it
    readonly property string home: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/icons"
    readonly property string conflux: "Conflux-Kirkshell"

    // Where the folders are, while Conflux is used: "file:///.../places/scalable/"
    // (IconTheme sets it), and their names ({ name: true })
    property string folders: ""
    property var folderNames: ({})

    // The address of a picture for this name, or ""
    function find(name) {
        if (!name) return "";
        // (in this order, a new accent color only has folders looked up again)
        if (folderNames[name] === true && folders !== "") return folders + name + ".svg";
        const path = Quickshell.iconPath(name, true);
        // A new address once the icon theme or colors change, so the icon
        // is drawn again. (Quickshell looks in "path" only for an icon the
        // theme doesn't have, and these are ones it has.)
        return path !== "" && Theme.iconRevision > 0 ? path + "?path=/kirkshell-" + Theme.iconRevision : path;
    }

    // Whether there is a line icon for this name: an app's own menu entries
    // ("New Window") name icons too, and most are common ones
    function isLine(name) {
        return LineIcons.find(name) !== null;
    }

    // The line icon for what a notification came with ("dialog-warning"), or
    // "" (an app's icon, say)
    function sign(name) {
        return LineIcons.signs[name] || "";
    }

    // Once Conflux has been downloaded
    function readNames() {
        folderList.reload();
    }

    // bin/kirkshell-icons wrote them, a name on each line. They are there
    // before the first icon is drawn, and only new ones are passed on, as
    // every icon is looked up again then (that takes a moment)
    FileView {
        id: folderList
        property string last: ""
        path: root.home + "/" + root.conflux + "/folders.list"
        blockLoading: true
        printErrors: false

        function read() {
            const now = text();
            if (now === last) return;
            last = now;
            const m = {};
            for (const name of now.split("\n")) if (name !== "") m[name] = true;
            root.folderNames = m;
        }

        onLoaded: read()
        Component.onCompleted: read()
    }
}
