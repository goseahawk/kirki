import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common
import qs.services

// Virtual desktops, drawn as small screens with their windows in them,
// like Plasma's pager. Click to switch, scroll to move between them.
Item {
    id: root

    required property var panel

    readonly property var monitor: Hyprland.monitorFor(panel.screen)
    readonly property int current: {
        const ws = monitor ? monitor.activeWorkspace : Hyprland.focusedWorkspace;
        return ws ? ws.id : 1;
    }
    // Desktops: as many as set, or more if windows are on higher ones
    readonly property int count: {
        let n = Settings.desktops;
        for (const ws of Hyprland.workspaces.values)
            if (ws.id > n && ws.id <= 20) n = ws.id;
        return n;
    }
    readonly property real ratio: panel.screen ? panel.screen.width / Math.max(1, panel.screen.height) : 16 / 10
    readonly property real cellHeight: height
    readonly property real cellWidth: Math.round(cellHeight * ratio)

    implicitWidth: row.implicitWidth
    implicitHeight: panel.thickness - 10

    function workspace(id) {
        for (const ws of Hyprland.workspaces.values)
            if (ws.id === id) return ws;
        return null;
    }

    function go(id) {
        Ui.hypr(`hl.dsp.focus({ workspace = ${id} })`);
    }

    Row {
        id: row
        height: parent.height
        spacing: 3

        Repeater {
            model: root.count

            Item {
                id: cell

                required property int index
                readonly property int desktop: index + 1
                readonly property bool active: desktop === root.current
                readonly property var ws: root.workspace(desktop)
                readonly property var mon: ws && ws.monitor ? ws.monitor : root.monitor
                readonly property var windows: Tasks.windows.filter(t => t.workspace && t.workspace.id === desktop)

                width: root.cellWidth
                height: root.cellHeight

                Rectangle {
                    anchors.fill: parent
                    radius: 6
                    color: cell.active ? Theme.accentSoft : area.containsMouse ? Theme.alpha(Theme.text, 0.12) : Theme.alpha(Theme.text, 0.06)
                    border.width: cell.active ? 1 : 0
                    border.color: Theme.alpha(Theme.accent, 0.7)
                }

                // Windows on this desktop
                Item {
                    anchors.fill: parent
                    anchors.margins: 2
                    clip: true

                    Repeater {
                        model: cell.windows

                        Rectangle {
                            required property var modelData
                            readonly property var o: modelData.lastIpcObject || ({})
                            readonly property var at: o.at || [0, 0]
                            readonly property var size: o.size || [0, 0]
                            readonly property real sx: cell.mon && cell.mon.width ? parent.width / (cell.mon.width / (cell.mon.scale || 1)) : 0
                            readonly property real sy: cell.mon && cell.mon.height ? parent.height / (cell.mon.height / (cell.mon.scale || 1)) : 0

                            visible: size[0] > 0 && sx > 0
                            x: (at[0] - (cell.mon ? cell.mon.x : 0)) * sx
                            y: (at[1] - (cell.mon ? cell.mon.y : 0)) * sy
                            width: Math.max(2, size[0] * sx)
                            height: Math.max(2, size[1] * sy)
                            radius: 2
                            color: Tasks.isActive(modelData) ? Theme.alpha(Theme.accent, 0.6) : Theme.alpha(Theme.text, 0.22)
                        }
                    }
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.go(cell.desktop)
                }

                Tooltip {
                    target: cell
                    show: area.containsMouse
                    text: "Desktop " + cell.desktop
                    subtext: {
                        const n = cell.windows.length;
                        if (n === 0) return "";
                        const titles = cell.windows.slice(0, 4).map(t => "• " + Tasks.titleOf(t));
                        if (n > 4) titles.push("and " + (n - 4) + " more");
                        return titles.join("\n");
                    }
                }
            }
        }
    }

    // Scrolling moves through desktops, wrapping around like Plasma's pager
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            const steps = wheelSteps.take(event);
            if (steps === 0) return;
            let next = root.current + (steps < 0 ? 1 : -1);
            if (next < 1) next = root.count;
            if (next > root.count) next = 1;
            root.go(next);
        }
    }

    WheelSteps {
        id: wheelSteps
        fingers: 600
        sideways: true
    }
}
