import QtQuick
import Quickshell
import qs.common
import qs.services

// Right-click menu of an app on the panel
PanelPopup {
    id: root

    popupName: "task-menu"
    wantsKeyboard: true
    popupWidth: 270
    popupHeight: menu.implicitHeight

    readonly property var group: Ui.popupData
    readonly property var windows: group ? group.windows : []

    function entries() {
        const g = group;
        if (!g) return [];
        const list = [];
        const entry = g.entry;
        const win = windows.length === 1 ? windows[0] : null;

        list.push({ header: true, text: Tasks.nameOf(g) });

        // The app's own actions ("New Window", "New Private Window", ...)
        if (entry) {
            for (const a of entry.actions) {
                const action = a;
                list.push({ text: action.name, icon: action.icon, appIcon: !Icons.isLine(action.icon), run: () => action.execute() });
            }
            list.push({ text: "Start New Instance", icon: "plus", run: () => Apps.launch(entry) });
            list.push({ separator: true });
        }

        if (win) {
            const desktops = Math.max(Settings.desktops, win.workspace ? win.workspace.id : 1);
            if (desktops > 1) {
                list.push({ header: true, text: "Move to Desktop" });
                for (let d = 1; d <= desktops; d++) {
                    const n = d;
                    const here = win.workspace && win.workspace.id === n;
                    list.push({ text: "Desktop " + n, icon: "", checked: here, enabled: !here,
                                run: () => Tasks.moveToDesktop(win, n) });
                }
                list.push({ separator: true });
            }
            const minimized = Tasks.isMinimized(win);
            list.push({ text: minimized ? "Restore" : "Minimize", icon: minimized ? "window-restore" : "minus",
                        run: () => minimized ? Tasks.activate(win) : Tasks.minimize(win) });
            // (Kirkshell maximizes floating windows itself, and tags them)
            const o = win.lastIpcObject || {};
            const maximized = o.fullscreen === 1 || (o.tags || []).indexOf("kirkshell-maximized") >= 0;
            list.push({ text: maximized ? "Restore Size" : "Maximize", icon: maximized ? "window-restore" : "square",
                        run: () => Tasks.toggleMaximize(win) });
        } else if (windows.length > 1) {
            list.push({ text: "Minimize All", icon: "minus", run: () => { for (const t of windows) Tasks.minimize(t); } });
        }

        // Kirkshell's title bar for this app (none for apps that draw their
        // own, unless changed here)
        const first = windows.length > 0 ? windows[0] : null;
        const app = first ? Tasks.appIdOf(first) : "";
        if (Settings.titleBars && app !== "" && app !== "org.quickshell") {
            const has = TitleBars.hasTitleBar(first, app);
            list.push({ text: "Show Title Bar", icon: "app-window", checked: has, run: () => TitleBars.setTitleBar(app, first, !has) });
        }

        if (entry) {
            const pinned = Apps.isPinned(entry);
            list.push({ text: pinned ? "Unpin from Panel" : "Pin to Panel", icon: pinned ? "pin-off" : "pin",
                        run: () => Apps.togglePinned(entry) });
        }

        if (windows.length > 0) {
            list.push({ separator: true });
            const all = windows.slice();
            list.push({ text: all.length > 1 ? "Close All" : "Close", icon: "x",
                        run: () => { for (const t of all) Tasks.close(t); } });
        }
        return list;
    }

    onOpened: {
        menu.entries = entries();
        menu.current = -1;
        menu.forceActiveFocus();
    }

    MenuList {
        id: menu
        anchors.fill: parent
        menuWidth: root.popupWidth
        onTriggered: Ui.close()
    }
}
