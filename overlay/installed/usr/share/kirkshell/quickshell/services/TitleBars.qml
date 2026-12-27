pragma Singleton

import QtQuick
import Quickshell
import qs.common

// Kirkshell's title bar goes by what each app asks for, as on Plasma and
// GNOME: an app that draws its own (Firefox, Chrome, GNOME's apps) gets none.
// The kirkshell-minimize plugin works that out and tags the windows (see
// hypr/kirkshell/windows.lua). Exceptions for an app are kept in
// Settings.withTitleBar and Settings.noTitleBar, which Hyprland reads, so a
// change reloads its config.
Singleton {
    id: root

    function norm(app) {
        return String(app || "").trim().toLowerCase();
    }
    function inList(list, app) {
        return (list || []).some(x => norm(x) === app);
    }
    function tagsOf(win) {
        const o = win ? win.lastIpcObject : null;
        return (o && o.tags) || [];
    }

    // The exception made for an app: true (a title bar), false (none) or null
    function exception(app) {
        const a = norm(app);
        if (inList(Settings.withTitleBar, a)) return true;
        if (inList(Settings.noTitleBar, a)) return false;
        return null;
    }

    // Does the window (of the app) have Kirkshell's title bar?
    function hasTitleBar(win, app) {
        return tagsOf(win).indexOf("kirkshell-no-title-bar") < 0 && exception(app) !== false;
    }

    // Would it have one without an exception?
    function automatic(win) {
        return tagsOf(win).indexOf("kirkshell-own-title-bar") < 0;
    }

    // Give the app's windows a title bar, or take it away: an exception,
    // unless that is what the app gets anyway (win: one of its windows)
    function setTitleBar(app, win, want) {
        const a = norm(app);
        if (a === "") return;
        const no = Array.from(Settings.noTitleBar || []).filter(x => norm(x) !== a);
        const yes = Array.from(Settings.withTitleBar || []).filter(x => norm(x) !== a);
        if (want !== automatic(win)) (want ? yes : no).push(a);
        Settings.noTitleBar = no;
        Settings.withTitleBar = yes;
        reloadTimer.restart();
    }

    // The app goes by what it asks for again
    function clearException(app) {
        const a = norm(app);
        Settings.noTitleBar = Array.from(Settings.noTitleBar || []).filter(x => norm(x) !== a);
        Settings.withTitleBar = Array.from(Settings.withTitleBar || []).filter(x => norm(x) !== a);
        reloadTimer.restart();
    }

    // The exceptions, for Kirkshell Settings: [{ app, name, icon, titleBar }]
    function exceptions() {
        const list = [];
        const seen = {};
        const add = (app, titleBar) => {
            const a = norm(app);
            if (a === "" || seen[a]) return;
            seen[a] = true;
            const entry = DesktopEntries.byId(a) || DesktopEntries.heuristicLookup(a);
            list.push({ app: a, name: entry ? entry.name : String(app), icon: entry ? entry.icon : "", titleBar: titleBar });
        };
        for (const a of (Settings.withTitleBar || [])) add(a, true);
        for (const a of (Settings.noTitleBar || [])) add(a, false);
        list.sort((x, y) => x.name.localeCompare(y.name));
        return list;
    }

    Timer {
        id: reloadTimer
        interval: 800
        onTriggered: Quickshell.execDetached(["hyprctl", "reload"])
    }
}
