import QtQuick
import QtQuick.Shapes
import qs.common

// kirki's updates as a line icon (the panel's status button and Quick Settings have it): an arrow in a ring while a
// new version is ready, the ring filling up step by step while one installs, and the restart arrow once it's done.
// Nothing while there's nothing to say (Kirkus.update). It changes only with a step, so it costs nothing meanwhile.
Item {
    id: root

    property int size: 16
    // (as LineIcon's)
    readonly property real thickness: 0.7 + size * 0.05
    readonly property bool running: Kirkus.update === "running"

    visible: Kirkus.update !== ""
    implicitWidth: size
    implicitHeight: size

    LineIcon {
        anchors.fill: parent
        visible: Kirkus.update === "restart"
        name: "rotate-cw"
        size: root.size
        color: Theme.accentWords
    }

    // (Lucide's circle-arrow-down, with the ring drawn as far as the update is)
    Shape {
        anchors.fill: parent
        visible: Kirkus.update === "ready" || root.running
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: root.thickness
            strokeColor: root.running ? Theme.mix(Theme.text, Theme.window, 0.65) : Theme.accentWords
            fillColor: "transparent"
            scale: Qt.size(root.size / 24, root.size / 24)
            PathAngleArc { centerX: 12; centerY: 12; radiusX: 10; radiusY: 10; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            strokeWidth: root.thickness
            strokeColor: root.running ? Theme.accentWords : "transparent"
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            scale: Qt.size(root.size / 24, root.size / 24)
            PathAngleArc {
                centerX: 12; centerY: 12; radiusX: 10; radiusY: 10
                startAngle: -90
                sweepAngle: 360 * Math.max(0.06, Kirkus.progress)
            }
        }
        ShapePath {
            strokeWidth: root.thickness
            strokeColor: root.running ? Theme.text : Theme.accentWords
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            scale: Qt.size(root.size / 24, root.size / 24)
            PathSvg { path: "M12 8v8 M8 12l4 4 4-4" }
        }
    }
}
