.pragma library

// kirki's own pages in Kirkshell Settings. (kirkus/ is what kirki adds to its Kirkshell; Kirkshell's own files
// only have a line here and there, marked "kirkus:", that brings it in.)
//
// KirkusShell.qml hands Ui.settingsPages the sidebar's entries, each after the page named in `after`; SettingsWindow shows the
// pages after Kirkshell's own, in the order of `stack` (SettingsPages.qml). Versions and History aren't in the
// sidebar: they're part of Updates, which opens them. kirk-system-update and the About page open them by these
// names (and the other names in `names`).

const pages = [
    { after: "network", id: "firewall", group: "devices", name: "Firewall", icon: "shield",
      words: "security block connections incoming other computers ufw kde connect" },
    { after: "datetime", id: "updates", group: "system", name: "Updates", icon: "refresh-cw",
      words: "kirki system update upgrade software new version versions what's new automatic history go back restart" },
    { after: "updates", id: "snapshots", group: "system", name: "Snapshots", icon: "history",
      words: "timeshift backup restore undo go back btrfs system" }
];

// What else Kirkshell's own pages are found by, for what kirki adds to them
const words = { "network": "2.4 5 ghz band headphones" };

// All of them, in the order of SettingsPages.qml
const stack = ["updates", "versions", "history", "snapshots", "firewall"];

// The pages that are part of another: that one is selected in the sidebar
const parts = { "versions": "updates", "history": "updates" };

const names = {
    "update": "updates", "system-update": "updates", "upgrade": "updates", "kirkus": "updates",
    "version": "versions", "snapshot": "snapshots", "timeshift": "snapshots", "backup": "snapshots",
    "ufw": "firewall", "security": "firewall"
};

// Kirkshell's pages, with kirki's
function add(kirkshellPages) {
    const all = kirkshellPages.map(p => words[p.id] ? Object.assign({}, p, { words: p.words + " " + words[p.id] }) : p);
    for (const p of pages) {
        const entry = { id: p.id, group: p.group, name: p.name, icon: p.icon, words: p.words };
        const at = all.findIndex(q => q.id === p.after);
        if (at < 0) all.push(entry);
        else all.splice(at + 1, 0, entry);
    }
    return all;
}

// Kirkshell's other names for its pages, with kirki's
function addNames(kirkshellNames) {
    return Object.assign({}, kirkshellNames, names);
}

// The page selected in the sidebar while this one is shown
function sidebar(id) {
    return parts[id] || id;
}
