import QtQml
import "../quickshell/services/kconfig.js" as KConfig

// Puts a color scheme, with an accent color worked into it, into kdeglobals,
// for the installer: the same as Kirkshell Settings > Appearance does, with
// its code. The new kdeglobals goes into the file RESULT. The names of the
// scheme and the accent color are left out: written afterwards
// (kwriteconfig6), they tell apps about the change.
//
//   QML_XHR_ALLOW_FILE_READ=1 QML_XHR_ALLOW_FILE_WRITE=1 /usr/lib/qt6/bin/qml --apptype core \
//       share/kirkshell-colors.qml -- KDEGLOBALS SCHEME SHA1 ACCENT RESULT
//
// SHA1 is the scheme file's, and ACCENT is "r,g,b".
QtObject {
    function file(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    // "" if it isn't there
    function read(path) {
        const r = new XMLHttpRequest();
        r.open("GET", file(path), false);
        r.send();
        return r.responseText || "";
    }

    Component.onCompleted: {
        const [globals, scheme, sha1, accent, result] = Qt.application.arguments.slice(-5);
        const colors = read(scheme);
        if (colors === "" || KConfig.color(accent) === null) {
            Qt.exit(1);
            return;
        }
        const text = KConfig.applyScheme(read(globals), colors, "", accent, sha1, false);
        const w = new XMLHttpRequest();
        w.onreadystatechange = () => {
            if (w.readyState === XMLHttpRequest.DONE) Qt.exit(read(result) === text ? 0 : 1);
        };
        w.open("PUT", file(result));
        w.send(text);
    }
}
