import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Polkit
import qs.common
import qs.services

// Kirkshell's admin password prompt: what an app gets when it asks the
// system for something only an administrator may do (polkit). Shown on the
// screen with keyboard focus, over everything; other screens are dimmed.
Scope {
    id: root

    PolkitAgent {
        id: agent
    }

    readonly property var flow: agent.flow
    readonly property bool active: agent.isActive
    readonly property bool showing: active && flow !== null && !Session.locked
    property var screen: null

    onShowingChanged: {
        if (!showing) return;
        screen = Ui.focusedScreen();
        Ui.close();
    }

    // The person asked for: you, when you may answer (with several people
    // who may, polkit lists them all)
    onFlowChanged: {
        if (!flow) return;
        const ids = flow.identities || [];
        const me = ids.find(i => !i.isGroup && i.string === User.login);
        if (me && flow.selectedIdentity !== me) flow.selectedIdentity = me;
    }

    function who(identity) {
        if (!identity) return "";
        const name = String(identity.displayName || "").split(",")[0].trim();
        return name !== "" ? name : identity.string;
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win

            required property var modelData
            readonly property bool main: modelData === root.screen

            screen: modelData
            visible: root.showing
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "kirkshell-password"
            WlrLayershell.keyboardFocus: main ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Rectangle {
                anchors.fill: parent
                color: Theme.alpha(Theme.ink, 0.55)
                opacity: win.visible ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.longAnim } }

                // a click outside the prompt does nothing
                MouseArea { anchors.fill: parent }
            }

            Loader {
                anchors.centerIn: parent
                active: win.main && root.showing
                sourceComponent: prompt
            }
        }
    }

    Component {
        id: prompt

        FocusScope {
            id: box

            readonly property var flow: root.flow
            readonly property bool waiting: flow && !flow.isResponseRequired
            readonly property string promptText: {
                const p = flow ? String(flow.inputPrompt || "").trim().replace(/:$/, "") : "";
                if (p !== "" && !/^password$/i.test(p)) return p;
                return flow && flow.identities.length > 1 ? "Password" : "Password for " + root.who(flow ? flow.selectedIdentity : null);
            }

            width: 440
            height: column.implicitHeight + 40
            focus: true

            function submit() {
                if (!flow || !flow.isResponseRequired) return;
                const text = field.text;
                field.text = "";
                flow.submit(text);
            }

            function cancel() {
                if (flow) flow.cancelAuthenticationRequest();
            }

            Keys.onEscapePressed: cancel()

            Component.onCompleted: field.forceFocus()

            Connections {
                target: box.flow
                function onIsResponseRequiredChanged() {
                    if (box.flow.isResponseRequired) field.forceFocus();
                }
                function onAuthenticationFailed() {
                    field.text = "";
                    shake.restart();
                }
            }

            Frame {
                anchors.fill: parent
                radius: Theme.hugeRadius
            }

            ColumnLayout {
                id: column
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 20
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14

                    EntryIcon {
                        Layout.alignment: Qt.AlignTop
                        name: box.flow && box.flow.iconName ? box.flow.iconName : ""
                        appIcon: true
                        instead: "lock"
                        size: 48
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        KText {
                            Layout.fillWidth: true
                            text: "Permission needed"
                            font.pointSize: Theme.fontSize * 1.25
                            font.weight: Font.DemiBold
                        }
                        KText {
                            Layout.fillWidth: true
                            text: box.flow ? box.flow.message : ""
                            wrapMode: Text.Wrap
                            elide: Text.ElideNone
                        }
                    }
                }

                // Who answers, when several people may
                KComboBox {
                    Layout.fillWidth: true
                    visible: box.flow !== null && box.flow.identities.length > 1
                    popupLayer: dropLayer
                    options: box.flow ? box.flow.identities.map((i, n) => ({
                        text: root.who(i) + (i.isGroup ? " (group)" : i.string !== root.who(i) ? " (" + i.string + ")" : ""),
                        value: n,
                        icon: i.isGroup ? "users" : "user"
                    })) : []
                    value: box.flow ? box.flow.identities.indexOf(box.flow.selectedIdentity) : 0
                    onActivated: v => {
                        box.flow.selectedIdentity = box.flow.identities[v];
                        field.forceFocus();
                    }
                }

                KTextField {
                    id: field
                    Layout.fillWidth: true
                    password: !(box.flow && box.flow.responseVisible)
                    placeholder: box.promptText
                    icon: "lock"
                    enabled: !box.waiting
                    onAccepted: box.submit()
                    Keys.onEscapePressed: box.cancel()

                    transform: Translate { id: nudge }
                    SequentialAnimation {
                        id: shake
                        loops: 2
                        NumberAnimation { target: nudge; property: "x"; to: -8; duration: 45 }
                        NumberAnimation { target: nudge; property: "x"; to: 8; duration: 90 }
                        NumberAnimation { target: nudge; property: "x"; to: 0; duration: 45 }
                    }
                }

                // What the system says (a wrong password, a locked account,
                // a fingerprint to touch)
                KText {
                    Layout.fillWidth: true
                    readonly property string said: box.flow ? String(box.flow.supplementaryMessage || "").trim() : ""
                    text: said !== "" ? said
                        : box.waiting ? "Checking…"
                        : box.flow && box.flow.failed ? "That didn't work. Try again." : ""
                    visible: text !== ""
                    color: box.flow && (box.flow.supplementaryIsError || (said === "" && !box.waiting && box.flow.failed))
                           ? Theme.negative : Theme.textMuted
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 8

                    // What is being asked for, for those who want to know
                    KText {
                        Layout.fillWidth: true
                        text: box.flow ? box.flow.actionId : ""
                        color: Theme.textMuted
                        font.pointSize: Theme.smallFontSize
                    }
                    KButton {
                        text: "Cancel"
                        onClicked: box.cancel()
                    }
                    KButton {
                        text: "OK"
                        primary: true
                        enabled: !box.waiting
                        onClicked: box.submit()
                    }
                }
            }

            DropDownLayer {
                id: dropLayer
                closeWhenInactive: false
            }
        }
    }
}
