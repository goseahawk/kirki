import QtQuick
import QtQuick.Layouts
import qs.common
import qs.services

// The Touchpad and Mouse pages. Their settings are kept where Plasma keeps
// them, so they are the same in Plasma and in Kirkshell, and they apply as
// soon as they change.
SettingsPage {
    id: page

    // "touchpad" or "mouse"
    property string kind: "touchpad"
    readonly property bool pad: kind === "touchpad"

    title: pad ? "Touchpad" : "Mouse"
    description: pad ? "Tapping, clicking, scrolling and pointer speed, for each touchpad."
                : "Buttons, scrolling and pointer speed, for each mouse."

    readonly property var devices: pad ? InputDevices.touchpads : InputDevices.mice
    property string chosen: ""
    readonly property var dev: {
        for (const d of devices)
            if (d.id === chosen) return d;
        return devices.length > 0 ? devices[0] : null;
    }

    function get(key) {
        InputDevices.pending;
        return InputDevices.value(dev, key);
    }
    function put(key, value) {
        InputDevices.set(dev, key, value);
    }

    // Plasma's steps for the scrolling speed
    readonly property var scrollSpeeds: [0.1, 0.3, 0.5, 0.75, 1, 1.5, 2, 3, 5, 10, 20]
    function speedIndex(f) {
        let best = 0;
        for (let i = 0; i < scrollSpeeds.length; i++)
            if (Math.abs(scrollSpeeds[i] - f) < Math.abs(scrollSpeeds[best] - f)) best = i;
        return best;
    }

    onShown: {
        message = "";
        InputDevices.refresh();
    }

    property string message: ""
    Connections {
        target: InputDevices
        function onFailed(text) { page.message = text; }
    }

    Note {
        Layout.leftMargin: 4
        visible: page.devices.length === 0
        font.pointSize: Theme.fontSize
        text: !InputDevices.ready ? "Looking for devices…"
              : page.pad ? "No touchpad found." : "No mouse found. Plug one in and it shows up here."
    }

    Card {
        visible: page.devices.length > 1

        ChoiceRow {
            title: "Device"
            note: page.pad ? "Each touchpad has its own settings." : "Each mouse has its own settings."
            popupLayer: page.popupLayer
            // (bcm5974 is the name of a MacBook's own touchpad)
            options: page.devices.map(d => ({ text: d.name === "bcm5974" ? "Built-in touchpad" : d.name, value: d.id }))
            value: page.dev ? page.dev.id : ""
            onActivated: v => page.chosen = v
        }
    }

    Card {
        visible: page.dev !== null

        SliderRow {
            title: "Pointer speed"
            from: -1
            to: 1
            step: 0.05
            value: Number(page.get("sensitivity") || 0)
            valueText: (value > 0 ? "+" : "") + value.toFixed(2)
            onMoved: v => page.put("sensitivity", Math.round(v * 100) / 100)
        }

        ChoiceRow {
            title: "Acceleration"
            note: value === "flat" ? "The pointer goes the same distance at any speed." : "Moving faster takes the pointer further."
            popupLayer: page.popupLayer
            options: [
                { text: "Standard", value: "adaptive" },
                { text: "None", value: "flat" }
            ]
            value: page.get("accel_profile") === "flat" ? "flat" : "adaptive"
            onActivated: v => page.put("accel_profile", v)
        }

        SwitchRow {
            visible: page.pad
            title: "Ignore it while typing"
            checked: page.get("disable_while_typing") === true
            onToggled: c => page.put("disable_while_typing", c)
        }

        SwitchRow {
            title: "Left-handed"
            note: "Swaps the left and right buttons."
            checked: page.get("left_handed") === true
            onToggled: c => page.put("left_handed", c)
        }

        SwitchRow {
            visible: !page.pad
            title: "Middle-click with both buttons"
            note: "Press the left and right buttons together."
            checked: page.get("middle_button_emulation") === true
            onToggled: c => page.put("middle_button_emulation", c)
        }
    }

    // Tapping and clicking: touchpads only
    Section {
        visible: page.pad && page.dev !== null
        title: "Tapping and clicking"

        Card {
            SwitchRow {
                title: "Tap to click"
                note: page.dev && page.dev.clicks_ignored ? "Stays on while the touchpad's physical clicks are ignored." : ""
                enabled: !(page.dev && page.dev.clicks_ignored)
                checked: page.get("tap_to_click") === true
                onToggled: c => page.put("tap_to_click", c)
            }

            SwitchRow {
                title: "Tap and drag"
                note: "Tap, then touch again and move."
                enabled: page.get("tap_to_click") === true
                checked: page.get("tap_and_drag") === true
                onToggled: c => page.put("tap_and_drag", c)
            }

            SwitchRow {
                title: "Drag lock"
                note: "Lifting a finger doesn't let go straight away."
                enabled: page.get("tap_to_click") === true && page.get("tap_and_drag") === true
                checked: page.get("drag_lock") === true
                onToggled: c => page.put("drag_lock", c)
            }

            ChoiceRow {
                title: "Tapping with two fingers"
                note: value === "lmr" ? "Three fingers right-click." : "Three fingers middle-click."
                enabled: page.get("tap_to_click") === true
                popupLayer: page.popupLayer
                options: [
                    { text: "Right-click", value: "lrm" },
                    { text: "Middle-click", value: "lmr" }
                ]
                value: page.get("tap_button_map") === "lmr" ? "lmr" : "lrm"
                onActivated: v => page.put("tap_button_map", v)
            }

            ChoiceRow {
                visible: !!page.dev && page.dev.clickpad
                title: "Right-click by pressing"
                popupLayer: page.popupLayer
                options: [
                    { text: "Anywhere, with two fingers", value: true },
                    { text: "The bottom-right corner", value: false }
                ]
                value: page.get("clickfinger_behavior") === true
                onActivated: v => page.put("clickfinger_behavior", v)
            }

            ChoiceRow {
                visible: InputDevices.kirkusClicks
                title: "Physical clicks"
                note: "Ignore them if the click is stuck or broken. Changes from your next login, and asks for your password."
                popupLayer: page.popupLayer
                options: [
                    { text: "Use them", value: false },
                    { text: "Ignore them", value: true }
                ]
                value: !!page.dev && page.dev.clicks_ignored
                onActivated: v => {
                    if (v !== (!!page.dev && page.dev.clicks_ignored)) InputDevices.setClicksIgnored(page.dev, v);
                }
            }
        }
    }

    Section {
        visible: page.dev !== null
        title: "Scrolling"

        Card {
            ChoiceRow {
                visible: page.pad
                title: "Scroll by sliding"
                popupLayer: page.popupLayer
                options: [
                    { text: "Two fingers", value: "2fg" },
                    { text: "Along the edge", value: "edge" }
                ]
                value: page.get("scroll_method") === "edge" ? "edge" : "2fg"
                onActivated: v => page.put("scroll_method", v)
            }

            SwitchRow {
                title: "Natural scrolling"
                note: page.pad ? "The content follows your fingers." : "The content follows the wheel, as on a phone."
                checked: page.get("natural_scroll") === true
                onToggled: c => page.put("natural_scroll", c)
            }

            SliderRow {
                title: "Scrolling speed"
                from: 0
                to: page.scrollSpeeds.length - 1
                step: 1
                value: page.speedIndex(Number(page.get("scroll_factor") || 1))
                valueText: "×" + page.scrollSpeeds[Math.round(value)]
                onMoved: v => page.put("scroll_factor", page.scrollSpeeds[Math.round(v)])
            }
        }
    }

    Note {
        Layout.leftMargin: 4
        visible: page.message !== ""
        text: page.message
        color: Theme.negative
    }
}
