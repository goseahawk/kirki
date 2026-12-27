pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common

// Alt+Tab: windows of the current desktop (and minimized ones), most
// recently used first. Hyprland's key bindings drive it; letting go of
// Alt switches to the selected window.
Singleton {
    id: root

    property bool active: false
    property var windows: []
    property int index: 0
    property var screen: null
    readonly property var current: active && windows.length > 0 ? windows[index] : null

    function snapshot() {
        const ws = Hyprland.focusedWorkspace;
        const wsId = ws ? ws.id : -1;
        const list = Tasks.windows.filter(t =>
            (t.workspace && t.workspace.id === wsId) || Tasks.isMinimized(t));
        list.sort((a, b) => Tasks.rank(a) - Tasks.rank(b));
        return list;
    }

    function start(step) {
        windows = snapshot();
        screen = Ui.focusedScreen();
        if (windows.length === 0) {
            Ui.hypr('hl.dsp.submap("reset")');
            return;
        }
        index = step > 0 ? Math.min(1, windows.length - 1) : windows.length - 1;
        active = true;
    }

    function next() {
        if (!active) start(1);
        else if (windows.length > 0) index = (index + 1) % windows.length;
    }

    function previous() {
        if (!active) start(-1);
        else if (windows.length > 0) index = (index - 1 + windows.length) % windows.length;
    }

    function accept() {
        if (!active) return;
        const t = current;
        active = false;
        windows = [];
        if (t) Tasks.activate(t);
    }

    function cancel() {
        active = false;
        windows = [];
    }

    function pick(i) {
        index = i;
        Ui.hypr('hl.dsp.submap("reset")');
        accept();
    }
}
