pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common

// Open windows, grouped by app the way Plasma's panel does it, plus the
// window actions (activate, minimize, close, ...).
Singleton {
    id: root

    // Order in which apps first appeared (Plasma adds new tasks at the end).
    // A plain object, changed in place, so reading it never re-triggers
    // the bindings that use it.
    readonly property var seen: ({ count: 0, order: {} })
    // Goes up when the open apps are put in a new order (by dragging them)
    property int arrangement: 0

    // Every window, but the menus and tooltips of X11 apps and the invisible
    // window holding older apps' tray icons (kirkshell-xembed-tray), which
    // Hyprland lists with the rest
    readonly property var windows: Hyprland.toplevels.values.filter(t => !isPopup(t) && !isTrayHelper(t))

    // Windows get a Wayland handle as they open; X11 menus and tooltips never
    // do. Until some window has had one, that can't be told apart from
    // handles not coming at all, so none are left out until then.
    property bool handlesWork: false
    readonly property bool anyHandle: Hyprland.toplevels.values.some(t => !!t.wayland)
    onAnyHandleChanged: if (anyHandle) handlesWork = true
    Component.onCompleted: if (anyHandle) handlesWork = true

    function isPopup(t) {
        if (t.wayland || !handlesWork) return false;
        const o = t.lastIpcObject;
        return !!(o && o.xwayland);
    }

    function isTrayHelper(t) {
        // (it never has a Wayland handle; other windows only briefly)
        if (t.wayland) return false;
        return t.title === "kirkshell-xembed-tray" || appIdOf(t) === "kirkshell-xembed-tray";
    }

    function appIdOf(t) {
        if (!t) return "";
        const w = t.wayland;
        if (w && w.appId) return w.appId;
        const o = t.lastIpcObject;
        return o && o["class"] ? o["class"] : "";
    }

    function titleOf(t) {
        if (!t) return "";
        if (t.title) return t.title;
        const w = t.wayland;
        return w && w.title ? w.title : "";
    }

    // The shell's own windows show as their entries in the app launcher
    readonly property var ownWindows: ({ "Kirkshell Settings": "kirkshell-settings" })

    function entryOf(t) {
        const id = appIdOf(t);
        if (id === "org.quickshell" && ownWindows[titleOf(t)]) {
            const e = DesktopEntries.byId(ownWindows[titleOf(t)]);
            if (e) return e;
        }
        return id ? DesktopEntries.heuristicLookup(id) : null;
    }

    function keyOf(t) {
        const e = entryOf(t);
        return e ? e.id : appIdOf(t);
    }

    function workspaceName(t) {
        if (t && t.workspace) return t.workspace.name;
        const o = t ? t.lastIpcObject : null;
        return o && o.workspace ? o.workspace.name : "";
    }

    // With no window active (the last one was minimized, or an empty desktop
    // is showing), Quickshell goes on calling the last one active
    property bool noneActive: false

    function isActive(t) {
        return t.activated && !noneActive;
    }

    function isMinimized(t) {
        const n = workspaceName(t);
        return n === "special:minimized" || n === "special:desktop";
    }

    // The apps on the panel: pinned apps first, then other open apps
    readonly property var groups: {
        const byKey = {};
        const order = [];
        const pinned = Settings.pinned;
        Apps.revision;
        root.arrangement;

        for (let i = 0; i < pinned.length; i++) {
            const e = Apps.resolve(pinned[i]);
            if (!e || byKey[e.id]) continue;
            // (pin: how it is written in the settings, kept when moving it)
            byKey[e.id] = { key: e.id, entry: e, appId: e.id, windows: [], pinned: true, pin: pinned[i] };
            order.push(e.id);
        }

        const extra = [];
        for (const t of windows) {
            const key = keyOf(t);
            if (key === "") continue;
            if (!byKey[key]) {
                byKey[key] = { key: key, entry: entryOf(t), appId: appIdOf(t), windows: [], pinned: false };
                extra.push(key);
            }
            byKey[key].windows.push(t);
        }
        extra.sort((a, b) => root.orderOf(a) - root.orderOf(b));
        // apps that were closed lose their place (they come back at the end)
        for (const k in seen.order)
            if (!byKey[k]) delete seen.order[k];
        return order.concat(extra).map(k => byKey[k]);
    }

    function orderOf(key) {
        if (seen.order[key] === undefined) seen.order[key] = ++seen.count;
        return seen.order[key];
    }

    // The places an app can be moved to on the panel, as its place among
    // the panel's apps once moved: pinned apps stay among the pinned ones,
    // and so does an app being pinned ("pin"); an open app can go anywhere
    // (among the pinned ones it gets pinned), unless it cannot be pinned.
    function allowedPlace(key, to, pin) {
        const group = groups.find(g => g.key === key) || null;
        const others = groups.filter(g => g.key !== key);
        const pinnedCount = others.filter(g => g.pinned).length;
        let low = 0;
        let high = others.length;
        if (!group || group.pinned || pin) high = pinnedCount;
        else if (!group.entry) low = pinnedCount;
        return Math.max(low, Math.min(high, to));
    }

    // Move an app to a new place on the panel (see allowedPlace). Pinned
    // apps keep their order; the other open apps keep theirs while they are
    // open. An app that is not on the panel yet (dragged from the launcher)
    // is pinned there.
    function place(key, to, entry, pin) {
        const list = groups;
        const group = list.find(g => g.key === key) || null;
        const others = list.filter(g => g.key !== key);
        const pinnedOthers = others.filter(g => g.pinned);
        to = allowedPlace(key, to, pin);
        entry = entry || (group ? group.entry : null);

        if ((group && group.pinned) || (entry && (pin || to < pinnedOthers.length))) {
            const pins = pinnedOthers.map(g => g.pin);
            pins.splice(to, 0, group && group.pinned ? group.pin : Apps.idOf(entry));
            // (and the pinned apps that are not installed now, at the end)
            const shown = list.filter(g => g.pinned).map(g => g.pin);
            Settings.pinned = pins.concat(Settings.pinned.filter(p => shown.indexOf(p) < 0));
        } else if (group) {
            const open = others.filter(g => !g.pinned).map(g => g.key);
            open.splice(to - pinnedOthers.length, 0, key);
            for (const k of open) seen.order[k] = ++seen.count;
            arrangement++;
        }
    }

    function nameOf(group) {
        if (group.entry) return group.entry.name;
        return group.appId;
    }

    function iconOf(group) {
        if (group.entry && group.entry.icon) return group.entry.icon;
        return group.appId;
    }

    function address(t) {
        return "0x" + t.address;
    }

    // Window actions, carried out by Kirkshell's Hyprland config
    function toggle(t) {
        Ui.hypr(`kirkshell.toggle("${address(t)}")`);
    }
    function activate(t) {
        Ui.hypr(`kirkshell.activate("${address(t)}")`);
    }
    function minimize(t) {
        Ui.hypr(`kirkshell.minimize("${address(t)}")`);
    }
    function toggleMaximize(t) {
        Ui.hypr(`kirkshell.toggle_maximize("${address(t)}")`);
    }
    function close(t) {
        Ui.hypr(`kirkshell.close("${address(t)}")`);
    }
    function moveToDesktop(t, desktop) {
        Ui.hypr(`kirkshell.move_to_desktop("${address(t)}", ${desktop})`);
    }

    // Plasma: clicking a group cycles through its windows when one of them
    // is active; otherwise it brings the most recently used one forward.
    function activateGroup(group) {
        const list = group.windows;
        if (list.length === 0) {
            if (group.entry) Apps.launch(group.entry);
            return;
        }
        if (list.length === 1) {
            toggle(list[0]);
            return;
        }
        const active = list.findIndex(t => isActive(t));
        if (active >= 0) {
            activate(list[(active + 1) % list.length]);
        } else {
            activate(lastUsed(list));
        }
    }

    // The window used last of these
    function lastUsed(windows) {
        return windows.reduce((a, b) => rank(b) < rank(a) ? b : a);
    }

    // The windows' addresses, the one used last first. (Like "seen", changed
    // in place.)
    readonly property var recent: ([])

    function used(address) {
        gone(address);
        recent.unshift(address);
    }

    function gone(address) {
        const i = recent.indexOf(address);
        if (i >= 0) recent.splice(i, 1);
    }

    // How long ago a window was used: 0 is the last one. Those not used since
    // the shell started come after, as Hyprland had them.
    function rank(t) {
        const i = recent.indexOf(t.address);
        if (i >= 0) return i;
        const o = t.lastIpcObject;
        return 1000 + (o && o.focusHistoryID !== undefined ? o.focusHistoryID : 1000);
    }

    // What happens most (another window active, a new title) Quickshell
    // follows by itself, and windows opening, closing and changing desktops
    // too. The rest it knows of them (lastIpcObject: tags, X11 apps' class,
    // where they are) has to be asked for again when it may have changed.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            switch (event.name) {
            case "activewindowv2":
                root.noneActive = event.data === "";
                // (this comes with each new title of the active window too)
                if (root.noneActive || event.data === root.recent[0]) break;
                root.used(event.data);
                if (pagerShown) windowsLater.restart();
                break;
            case "closewindow":
                root.gone(event.data);
                if (pagerShown) windowsLater.restart();
                break;
            case "openwindow":
            case "movewindowv2":
            case "changefloatingmode":
            case "fullscreen":
                windowsLater.restart();
                break;
            case "custom":
                if (event.data.startsWith("kirkshell-maximized,") || event.data.startsWith("kirkshell-title-bar,"))
                    windowsLater.restart();
                break;
            case "workspacev2":
            case "createworkspacev2":
            case "destroyworkspacev2":
            case "moveworkspacev2":
            case "focusedmonv2":
            case "monitoraddedv2":
            case "monitorremovedv2":
                desktopsLater.restart();
                break;
            }
        }
        // (its little screens show where the windows are)
        readonly property bool pagerShown: Settings.desktops > 1
    }

    Timer {
        id: windowsLater
        interval: 80
        onTriggered: Hyprland.refreshToplevels()
    }

    Timer {
        id: desktopsLater
        interval: 80
        onTriggered: {
            Hyprland.refreshWorkspaces();
            Hyprland.refreshMonitors();
        }
    }
}
