import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Where the minimize animation is drawn: a see-through layer over everything
// on one screen, there only while a window is going or coming back. Clicks
// go through it.
Scope {
    id: root

    required property var modelData

    readonly property var mine: MinimizeAnimation.running.filter(a => a.screen === root.modelData)

    LazyLoader {
        active: root.mine.length > 0

        PanelWindow {
            id: overlay

            screen: root.modelData
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "kirkshell-effects"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Repeater {
                model: ScriptModel {
                    values: root.mine
                    objectProp: "id"
                }

                GenieAnimation {
                    required property var modelData
                    anim: modelData
                    width: overlay.width
                    height: overlay.height
                }
            }
        }
    }
}
