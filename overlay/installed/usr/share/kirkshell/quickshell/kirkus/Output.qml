import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common

// An update's own output, following along while it runs
Rectangle {
    id: root

    function add(lines, fresh) {
        const following = view.atYEnd || output.count === 0;
        if (fresh) output.clear();
        for (const line of lines) output.append({ line: line });
        if (output.count > 6000) output.remove(0, output.count - 6000);
        if (following) Qt.callLater(view.positionViewAtEnd);
    }

    Layout.fillWidth: true
    implicitWidth: 400
    implicitHeight: 260
    radius: Theme.cardRadius
    color: Theme.card
    border.width: 1
    border.color: Theme.edge

    ListModel {
        id: output
    }

    ListView {
        id: view
        anchors.fill: parent
        anchors.margins: 14
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: output

        delegate: Text {
            required property string line
            width: ListView.view.width
            text: line
            color: Theme.text
            font.family: Theme.value("General", "fixed", "Hack,10").split(",")[0]
            font.pointSize: Theme.smallFontSize
            textFormat: Text.PlainText
            wrapMode: Text.WrapAnywhere
        }
    }

    KText {
        anchors.centerIn: parent
        visible: output.count === 0
        text: "Nothing yet."
        color: Theme.textMuted
    }

    // Where in it you are
    Rectangle {
        visible: view.contentHeight > view.height
        anchors.right: parent.right
        anchors.rightMargin: 4
        y: view.y + (view.height - height) * view.visibleArea.yPosition / Math.max(0.0001, 1 - view.visibleArea.heightRatio)
        width: 4
        height: Math.max(24, view.height * view.visibleArea.heightRatio)
        radius: 2
        color: Theme.alpha(Theme.text, 0.25)
    }
}
