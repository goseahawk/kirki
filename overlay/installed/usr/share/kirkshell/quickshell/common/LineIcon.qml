import QtQuick
import QtQuick.Shapes
import "lineicons.js" as LineIcons

// One of Kirkshell's line icons (lineicons.js has them), in any color and
// size. (The login screen has a copy.)
Item {
    id: root

    property string name: ""
    // The one to show if there is none of that name
    property string fallback: ""
    property int size: 22
    // (not a see-through one: its lines would show where they cross)
    property color color: Theme.text
    // How thick its lines are. (In step with the size, small icons would
    // look faint and big ones heavy.)
    property real thickness: 0.7 + size * 0.05

    readonly property var icon: {
        const found = LineIcons.find(name) || LineIcons.find(fallback);
        if (!found && name !== "") console.warn("There is no line icon", name);
        return found || LineIcons.icon("");
    }

    implicitWidth: size
    implicitHeight: size

    component Lines: ShapePath {
        property alias path: svg.path
        strokeWidth: root.thickness
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap
        joinStyle: ShapePath.RoundJoin
        // (they are drawn in a square of 24 by 24)
        scale: Qt.size(root.size / 24, root.size / 24)
        PathSvg { id: svg }
    }

    // (a Shape takes its own size from what is drawn, so it can't be the
    // icon itself: the icon would be off center)
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        Lines { path: root.icon.lines; strokeColor: root.color }
        Lines { path: root.icon.dim; strokeColor: Qt.alpha(root.color, root.color.a * 0.35) }
        ShapePath {
            fillColor: root.color
            strokeColor: "transparent"
            strokeWidth: -1
            scale: Qt.size(root.size / 24, root.size / 24)
            PathSvg { path: root.icon.fill }
        }
    }
}
