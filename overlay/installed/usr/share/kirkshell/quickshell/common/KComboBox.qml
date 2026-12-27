import QtQuick

// A box to choose one of a list of options, as wide as what it shows. Needs
// the window's DropDownLayer as `popupLayer`.
Item {
    id: root

    // [{ text, value, icon (optional), appIcon: true if the icon is an app's }]
    property var options: []
    property var value
    property Item popupLayer: null
    readonly property bool hovered: mouse.containsMouse
    readonly property var currentOption: {
        const v = JSON.stringify(value);
        for (const o of options)
            if (JSON.stringify(o.value) === v) return o;
        return null;
    }
    readonly property string currentText: currentOption ? currentOption.text : ""
    readonly property string currentIcon: currentOption && currentOption.icon ? currentOption.icon : ""
    readonly property bool hasIcon: currentIcon !== "" || (currentOption !== null && !!currentOption.appIcon)

    signal activated(var value)

    implicitWidth: Math.ceil(Math.max(110, Math.min(320, label.x + label.implicitWidth + 36)))
    implicitHeight: 34
    activeFocusOnTab: true

    function openList() {
        if (popupLayer && options.length > 0)
            popupLayer.open(root, options, value, v => root.activated(v));
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: !root.enabled ? Theme.controlOff
             : mouse.pressed ? Theme.controlPressed : root.hovered ? Theme.controlHover : Theme.control
        border.width: root.activeFocus ? 2 : 0
        border.color: Theme.accent

        Behavior on color { ColorAnimation { duration: Theme.shortAnim } }
    }

    EntryIcon {
        id: optionIcon
        visible: root.hasIcon
        // (in the middle of the room for it, whichever size it has)
        x: 18 - width / 2
        anchors.verticalCenter: parent.verticalCenter
        name: root.currentIcon
        appIcon: root.currentOption !== null && !!root.currentOption.appIcon
        fallback: "application-x-executable"
        size: appIcon ? 20 : 16
        color: label.color
        opacity: root.enabled || !appIcon ? 1 : 0.5
    }

    KText {
        id: label
        x: root.hasIcon ? 36 : 12
        width: Math.max(0, arrow.x - 6 - x)
        anchors.verticalCenter: parent.verticalCenter
        text: root.currentText
        color: root.enabled ? Theme.text : Theme.textMuted
    }

    LineIcon {
        id: arrow
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        name: "chevron-down"
        size: 16
        color: label.color
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.openList()
    }

    Keys.onSpacePressed: openList()
    Keys.onReturnPressed: openList()
    Keys.onEnterPressed: openList()
}
