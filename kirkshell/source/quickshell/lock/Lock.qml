import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import qs.common
import qs.services

// The lock screen, over your wallpaper: the time, your picture and a box for
// your password (LockSurface.qml draws it on each screen).
Scope {
    id: root

    // Shared by the lock screens on all monitors
    property string password: ""
    property string error: ""
    property bool busy: false
    property bool capsLock: false
    property int shakes: 0

    function submit() {
        if (busy || password === "") return;
        error = "";
        busy = true;
        if (!pam.start()) {
            busy = false;
            error = "Could not check your password";
        }
    }

    // (what was wrong with the last password isn't about the next one)
    function edit(text) {
        password = text;
        error = "";
    }

    function checkCapsLock() {
        caps.running = true;
    }

    Connections {
        target: Session
        function onLockedChanged() {
            root.password = "";
            root.error = "";
            root.busy = false;
            if (Session.locked) root.checkCapsLock();
        }
    }

    PamContext {
        id: pam

        // Errors PAM explains itself (for example too many tries)
        property string lastError: ""

        config: "login"
        onPamMessage: if (messageIsError) lastError = message
        onResponseRequiredChanged: {
            if (!responseRequired) return;
            respond(root.password);
        }
        onCompleted: result => {
            root.busy = false;
            if (result === PamResult.Success) {
                Session.unlock();
            } else {
                root.error = pam.lastError !== "" ? pam.lastError : "Incorrect password";
                root.password = "";
                root.shakes++;
            }
            pam.lastError = "";
        }
        onError: err => {
            root.busy = false;
            root.error = "Could not check your password";
            root.password = "";
        }
    }

    // Caps Lock state, from Hyprland
    Process {
        id: caps
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const kbs = JSON.parse(text).keyboards || [];
                    const main = kbs.find(k => k.main) || kbs[0];
                    root.capsLock = !!(main && main.capsLock);
                } catch (e) {
                    root.capsLock = false;
                }
            }
        }
    }

    WlSessionLock {
        id: lock
        locked: Session.locked

        LockSurface {
            lock: root
        }
    }
}
