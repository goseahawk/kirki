import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common
import qs.settings

// Firewall: ufw on or off. Whether it's on is in its settings file, which everyone can read; kirk-firewall turns it
// on or off as root, through pkexec. On, as kirki sets it up, other computers can't connect to this one, except
// phones with KDE Connect.
SettingsPage {
    id: page

    title: "Firewall"
    description: "The firewall keeps other computers on your network from connecting to this one. Your apps can still reach the internet, and phones can still pair with KDE Connect."

    // "on", "off", or "" if ufw isn't installed
    property string firewall: ""
    // The switch, until the firewall is that way; what went wrong last
    property var wanted: null
    property string error: ""

    function set(on) {
        if (setter.running) return;
        error = "";
        wanted = on;
        setter.command = Kirkus.asRoot("kirk-firewall", [on ? "on" : "off"]);
        setter.running = true;
    }

    FileView {
        path: Kirkus.top + "/etc/ufw/ufw.conf"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: page.firewall = Kirkus.keys(text()).ENABLED === "yes" ? "on" : "off"
        onLoadFailed: page.firewall = ""
    }

    Process {
        id: setter
        stderr: StdioCollector {
            id: setterSaid
        }
        onExited: code => {
            const on = page.wanted;
            page.wanted = null;
            if (code !== 0) page.error = Kirkus.failure(code, setterSaid.text, on ? "The firewall couldn't be turned on." : "The firewall couldn't be turned off.");
        }
    }

    Note {
        visible: page.error !== ""
        Layout.fillWidth: true
        Layout.leftMargin: 4
        text: page.error
        color: Theme.negative
    }

    Card {
        SwitchRow {
            title: "Firewall"
            note: page.firewall === "" ? "The firewall (ufw) isn't installed on this computer."
                : checked ? "Other computers can't connect to this one."
                : "Other computers on your network can connect to this one, and to what it shares."
            checked: page.wanted !== null ? page.wanted : page.firewall === "on"
            enabled: page.firewall !== "" && !setter.running
            onToggled: c => {
                if (enabled) page.set(c);
            }
        }
    }

    // ---- Everything else, in KDE's firewall settings (plasma-firewall, which isn't in the launcher)
    Section {
        visible: page.firewall !== ""
        title: "More"
        note: "To let other computers connect to an app on this one, such as a game, or to see what the firewall lets in."

        KButton {
            text: "Edit Rules…"
            onClicked: Quickshell.execDetached(["env", "QT_QUICK_CONTROLS_STYLE=org.kde.desktop", "kcmshell6", "kcm_firewall"])
        }
    }
}
