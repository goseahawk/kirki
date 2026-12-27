pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// "Block sleep and screen locking" from the battery pop-up
Singleton {
    readonly property Process process: Process {
        command: ["systemd-inhibit", "--what=idle:sleep", "--who=Kirkshell",
                  "--why=Blocked from the panel", "--mode=block", "sleep", "infinity"]
    }
}
