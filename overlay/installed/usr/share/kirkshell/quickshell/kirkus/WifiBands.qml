import QtQuick
import Quickshell
import Quickshell.Io

// Which saved Wi-Fi networks stay off 2.4 GHz, for their switches in Settings > Network. kirk-wifi-band does the rest:
// it turns 2.4 GHz off and on, and moves Wi-Fi to 5 GHz by itself while Bluetooth headphones are connected.
Scope {
    id: root

    // The saved networks, as the page has them ([{ uuid, active, … }]). Which band each may use is read again
    // whenever the page reads them.
    property var networks: []
    // Whether this computer's Wi-Fi has 5 GHz. Without it, 2.4 GHz is all there is.
    property bool has5: false
    // The networks that stay off 2.4 GHz, by their UUIDs
    property var off: []

    // The network that was switched last, to what, and what there is to say about it: went wrong, or isn't in reach
    // on 5 GHz. (One that's in use is joined again, which takes a few seconds.)
    property var last: ({ uuid: "", on: true })
    property bool switching: false
    property bool failed: false
    property string message: ""

    function on(network) {
        return switching && last.uuid === network.uuid ? last.on : off.indexOf(network.uuid) < 0;
    }

    function said(network) {
        return last.uuid === network.uuid && (failed || network.active) ? message : "";
    }

    function set(network, on) {
        if (setter.running) return;
        message = "";
        last = { uuid: network.uuid, on: on };
        switching = true;
        setter.command = [Kirkus.bin + "/kirk-wifi-band", on ? "any" : "5", network.uuid];
        setter.running = true;
    }

    onNetworksChanged: read()

    // (asked for while it's reading: what it reads may be out of date by now)
    property bool again: false
    function read() {
        again = reader.running;
        if (networks.length === 0 || again) return;
        reader.command = ["nmcli", "-t", "-f", "connection.uuid,802-11-wireless.band", "connection", "show"].concat(networks.map(n => n.uuid));
        reader.running = true;
    }

    Process {
        id: reader
        stdout: StdioCollector {
            // connection.uuid:UUID and 802-11-wireless.band:BAND for each network ("a": only 5 GHz)
            onStreamFinished: {
                if (root.again) return;
                const found = [];
                let uuid = "";
                for (const line of text.split("\n")) {
                    if (line.startsWith("connection.uuid:")) uuid = line.slice(16);
                    else if (/^802-11-wireless\.band:(a|6GHz)$/.test(line)) found.push(uuid);
                }
                root.off = found;
                if (!setter.running) root.switching = false;
            }
        }
        onExited: if (root.again) Qt.callLater(root.read)
    }

    Process {
        running: true
        command: ["nmcli", "-t", "-f", "GENERAL.TYPE,WIFI-PROPERTIES.5GHZ", "device", "show"]
        stdout: StdioCollector {
            onStreamFinished: root.has5 = /^WIFI-PROPERTIES\.5GHZ:(yes|unknown)$/m.test(text)
        }
    }

    Process {
        id: setter
        stderr: StdioCollector {
            id: complaint
        }
        onExited: code => {
            root.failed = code !== 0 && code !== 3;
            if (code === 3) root.message = "It isn't in reach on 5 GHz here. You're still connected, but this computer won't join it here again while 2.4 GHz is off.";
            else if (root.failed) root.message = complaint.text.trim().split("\n").pop() || "That didn't work.";
            root.read();
        }
    }
}
