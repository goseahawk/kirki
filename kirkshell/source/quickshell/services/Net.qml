pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Networking

// Network state for the tray icon and the networks pop-up (NetworkManager)
Singleton {
    id: root

    readonly property bool available: Networking.backend !== NetworkBackendType.None
    readonly property var devices: Networking.devices.values
    readonly property var wifi: devices.find(d => d.type === DeviceType.Wifi) || null
    readonly property var wired: devices.find(d => d.type === DeviceType.Wired && d.connected)
                                 || devices.find(d => d.type === DeviceType.Wired) || null
    // (by how strong they are as the icons show it, then by name: signals
    // change all the time, and the rows shouldn't change places as often)
    readonly property var networks: {
        if (!wifi) return [];
        const list = wifi.networks.values.slice();
        list.sort((a, b) => (b.connected - a.connected) || (b.known - a.known)
                            || (level(b.signalStrength) - level(a.signalStrength)) || a.name.localeCompare(b.name));
        return list;
    }
    readonly property var activeWifi: networks.find(n => n.connected) || null
    readonly property bool wiredConnected: wired !== null && wired.connected
    readonly property bool connecting: (wifi !== null && wifi.state === ConnectionState.Connecting)
                                       || (wired !== null && wired.state === ConnectionState.Connecting)

    readonly property string icon: {
        if (wiredConnected) return "network";
        return wired && !wifi ? "unplug" : wifiIcon;
    }
    readonly property string wifiIcon: {
        if (activeWifi) return signalIcon(activeWifi.signalStrength);
        if (!wifi || !Networking.wifiEnabled) return "wifi-off";
        return wifi.state === ConnectionState.Connecting ? "wifi-level-1" : "wifi-level-0";
    }

    readonly property string status: {
        if (!available) return "Networks are not available";
        if (wiredConnected && activeWifi) return "Connected to " + activeWifi.name + " and a wired network";
        if (wiredConnected) return "Connected to a wired network";
        if (activeWifi) return "Connected to " + activeWifi.name;
        if (connecting) return "Connecting…";
        if (wifi && !Networking.wifiEnabled) return "Wi-Fi is off";
        return "Not connected";
    }

    function level(s) {
        return s >= 0.75 ? 4 : s >= 0.5 ? 3 : s >= 0.25 ? 2 : s > 0.05 ? 1 : 0;
    }

    function signalIcon(s) {
        return "wifi-level-" + level(s);
    }

    function secured(n) {
        return n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Unknown;
    }

    // Networks need a password unless known or open
    function needsPassword(n) {
        return !n.known && secured(n);
    }
}
