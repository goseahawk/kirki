import QtQuick

// The icon of an entry in a menu or a list: one of the shell's line icons,
// or an app's picture (`appIcon`)
Item {
    id: root

    property string name: ""
    property bool appIcon: false
    // For an app without a picture: another one, or a line icon
    property string fallback: ""
    property string instead: ""
    property int size: 16
    // The line icon's
    property color color: Theme.text

    readonly property bool missing: appIcon && instead !== "" && !picture.found

    implicitWidth: size
    implicitHeight: size

    LineIcon {
        anchors.centerIn: parent
        visible: !root.appIcon || root.missing
        name: !root.appIcon ? root.name : root.missing ? root.instead : ""
        // (pictures fill their square, line icons leave some room)
        size: root.appIcon ? Math.round(root.size * 0.8) : root.size
        color: root.color
    }

    KIcon {
        id: picture
        visible: root.appIcon && !root.missing
        name: root.appIcon ? root.name : ""
        fallback: root.appIcon ? root.fallback : ""
        implicitSize: root.size
    }
}
