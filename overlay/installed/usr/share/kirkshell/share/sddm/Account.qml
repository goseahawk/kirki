import QtCore
import QtQuick
import "signin.js" as Look

// One account, and how its owner's screens look: colors, clock and picture,
// and the wallpaper, already blurred and dimmed, which this item shows. They
// are in a folder only Kirkshell's admin helper writes in (share/
// kirkshell-admin, "look"), and each is checked here again.
Image {
    id: account

    // (from SDDM)
    required property int index
    required property string name
    required property string realName
    required property string homeDir
    required property string icon

    readonly property string login: name
    readonly property string title: realName !== "" ? realName : name
    readonly property string folder: "file://" + config.looks + "/" + encodeURIComponent(name) + "/"

    readonly property color accent: read("accent", /^#[0-9a-f]{6}$/, "#9b6ef3")
    readonly property color accentText: read("accentText", /^#[0-9a-f]{6}$/, "#ffffff")
    readonly property string font: read("font", /./, "Google Sans")
    readonly property string timeFormat: read("time", /h/i, Qt.locale().timeFormat(Locale.ShortFormat))
    readonly property string dateFormat: read("date", /d/, Look.dateFormat("dddd, MMMM d", Qt.locale().dateFormat(Locale.ShortFormat)))
    readonly property string language: read("locale", /^[a-zA-Z_]+$/, "")
    // The size each monitor's picture has in Kirkshell: "eDP1=1 HDMI1=1.5"
    readonly property string scales: read("scales", /=/, "")
    // The one they have in Kirkshell, or the one SDDM found, unless it is the
    // gray one it has for everybody
    readonly property url picture: read("picture", /./, "") !== "" ? folder + "picture.png"
        : /\/\.face\.icon$/.test(icon) && icon !== "file://" + homeDir + "/.face.icon" ? "" : icon

    function read(key, pattern, fallback) {
        const v = String(look.location) !== "" ? String(look.value(key, "")) : "";
        return pattern.test(v) ? v : fallback;
    }

    function dateText(date) {
        return (language !== "" ? Qt.locale(language) : Qt.locale()).toString(date, dateFormat);
    }

    // A monitor's scale, or 0 ("HDMI1" is HDMI-1 here, HDMI-A-1 in Kirkshell)
    function scaleOf(monitor) {
        const plain = monitor.replace("HDMI-A-", "HDMI").replace(/-/g, "");
        const own = scales.split(" ").find(s => s.startsWith(plain + "="));
        return own ? Number(own.slice(plain.length + 1)) || 0 : 0;
    }

    // As large as it takes to fill the screen, with its edges, where the blur
    // ends, out of sight (as in Backdrop.qml)
    readonly property int spare: 12
    readonly property real grow: status !== Image.Ready ? 1
        : Math.max(parent.width / Math.max(1, implicitWidth - 2 * spare), parent.height / Math.max(1, implicitHeight - 2 * spare))

    anchors.centerIn: parent
    width: implicitWidth * grow
    height: implicitHeight * grow
    source: read("wallpaper", /./, "") !== "" ? folder + "wallpaper.png" : ""
    asynchronous: true

    Settings {
        id: look
        location: account.folder + "look.conf"
    }
}
