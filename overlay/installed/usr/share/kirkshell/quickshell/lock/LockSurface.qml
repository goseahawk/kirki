import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// One monitor's lock screen: SignIn.qml over the wallpaper, blurred
WlSessionLockSurface {
    id: root

    required property var lock

    color: Theme.ink

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Connections {
        target: root.lock
        function onShakesChanged() { signIn.shake(); }
    }

    // Fade in
    Item {
        anchors.fill: parent
        opacity: 0
        Component.onCompleted: opacity = 1
        Behavior on opacity { NumberAnimation { duration: 250 } }

        Backdrop {
            anchors.fill: parent
            screenName: root.screen ? root.screen.name : ""
        }

        SignIn {
            id: signIn
            anchors.fill: parent

            now: clock.date
            timeFormat: Settings.timeFormat(false)
            dateText: Settings.dateText(clock.date, "dddd, MMMM d")
            name: User.name
            picture: User.avatarUrl
            emblem: BirdIcon {
                body: Theme.bone
                instead: "user"
                size: 64
            }

            password: root.lock.password
            busy: root.lock.busy
            error: root.lock.error
            hint: root.lock.capsLock ? "Caps Lock is on" : ""
            onEdited: text => root.lock.edit(text)
            onSubmitted: root.lock.submit()
            onCapsLockPressed: root.lock.checkCapsLock()

            // The last two would close everything without saving, so they ask
            // for a second click
            powerButtons: [
                { key: "sleep", icon: "moon", text: "Sleep" },
                { key: "restart", icon: "rotate-cw", text: "Restart", again: "Click again to restart" },
                { key: "shutdown", icon: "power", text: "Shut Down", again: "Click again to shut down" }
            ]
            onPowerPressed: key => Quickshell.execDetached(
                ["systemctl", { sleep: "suspend", restart: "reboot", shutdown: "poweroff" }[key]])

            // The keyboard layout (click for the next one) and the battery
            SignIn.Pill {
                visible: Keyboard.activeLayouts.length > 1
                width: layoutName.implicitWidth + 28

                SignIn.Words {
                    id: layoutName
                    anchors.centerIn: parent
                    text: Keyboard.activeLabel
                }
                SignIn.Press {
                    onAct: Keyboard.next()
                }
            }
            SignIn.Pill {
                visible: Power.hasBattery
                width: battery.implicitWidth + 28

                Row {
                    id: battery
                    anchors.centerIn: parent
                    spacing: 8

                    LineIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: Power.icon
                        size: 20
                        color: Power.low ? signIn.errorColor : signIn.dimmed
                    }
                    SignIn.Words {
                        text: Power.percent + "%" + (Power.charging ? ", charging" : "")
                    }
                }
            }
        }
    }
}
