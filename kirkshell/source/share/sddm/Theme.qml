pragma Singleton

import QtQuick
import "contrast.js" as Contrast

// The login screen's colors and fonts, by the names they have in the shell
// (quickshell/common/Theme.qml), for the files it shares with the lock
// screen. Main.qml sets the ones of the account that is picked.
QtObject {
    readonly property color ink: "#16171b"
    readonly property color bone: "#f3efe6"
    readonly property color text: bone

    property color accent: "#9b6ef3"
    property color accentText: "#ffffff"
    readonly property color accentFill: Contrast.fill(accent, accentText)
    readonly property color accentFillHover: Contrast.mix(accentFill, Contrast.away(accentText), 0.1)
    readonly property color accentFillPressed: Contrast.mix(accentFill, Contrast.away(accentText), 0.2)

    property string fontFamily: "Google Sans"
    readonly property string brandFont: "DM Sans"

    // (copies of the ones Kirkshell downloaded: SDDM can't look into home
    // folders)
    property FontLoader textFont: FontLoader { source: "fonts/GoogleSans.ttf" }
    property FontLoader clockFont: FontLoader { source: "fonts/DMSans.ttf" }

    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }
}
