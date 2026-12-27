-- Keyboard, mouse and touchpad: taken from your Plasma settings when it has
-- them, so the keyboard layout and touchpad behave the same in both sessions.

local kde = require("kirkshell.kde")
local K = kirkshell

-- The keyboard: layouts, key repeat and NumLock, from where Plasma keeps
-- them (kxkbrc and kcminputrc). Kirkshell Settings saves them there too,
-- then runs this to use them at once.
function kirkshell.apply_keyboard()
    local kb = kde.keyboard()
    hl.config({
        input = {
            kb_layout = kb.layout or "us",
            kb_variant = kb.variant or "",
            kb_model = kb.model or "",
            kb_options = kb.options or "",
            repeat_delay = kb.repeat_delay or 600,
            repeat_rate = kb.repeat_rate or 25,
            numlock_by_default = kb.numlock or false,
        },
    })
    return hl.dsp.no_op()
end

kirkshell.apply_keyboard()

hl.config({
    input = {
        -- Like Plasma: click a window to focus it, scrolling works on the
        -- window under the pointer without focusing it.
        follow_mouse = 2,
        float_switch_override_focus = 0,

        -- Like Plasma, a touchpad you can press down to click (nearly all
        -- of them) does not tap to click unless that is turned on for it;
        -- Kirkus turns it on for the laptop's own touchpad. (Hyprland on its
        -- own would tap on every touchpad.)
        touchpad = {
            tap_to_click = false,
            natural_scroll = false,
            disable_while_typing = true,
            clickfinger_behavior = false,
            middle_button_emulation = false,
        },
    },

    gestures = {
        workspace_swipe_distance = 300,
        workspace_swipe_cancel_ratio = 0.3,
        workspace_swipe_create_new = false,
    },

    cursor = {
        sync_gsettings_theme = true,
        hide_on_key_press = false,
        no_warps = true,
    },

    binds = {
        scroll_event_delay = 150,
        -- A window only starts to move once the pointer has gone a few pixels
        -- with the button held, so a click on a title bar (or a trackpad
        -- that shakes a little) neither moves it nor brings a maximized window
        -- back to its own size.
        drag_threshold = 4,
    },

    misc = {
        middle_click_paste = true,
        focus_on_activate = true,
        mouse_move_enables_dpms = true,
        key_press_enables_dpms = true,
    },
})

-- Touchpads and mice ---------------------------------------------------------
-- Their settings live where Plasma keeps them (kcminputrc), so both sessions
-- share them: Kirkshell Settings saves them there, and so does Plasma's own
-- System Settings. What Kirkshell does when nothing is saved:

-- (the same as Plasma's, which are libinput's: tapping is on only for a
-- touchpad without a button, see apply_input_devices)
K.touchpad_defaults = {
    enabled = true,
    tap_to_click = false,
    tap_and_drag = true,
    drag_lock = 0,
    tap_button_map = "lrm",
    clickfinger_behavior = false,
    natural_scroll = false,
    scroll_method = "2fg",
    scroll_factor = 1,
    sensitivity = 0,
    accel_profile = "adaptive",
    disable_while_typing = true,
    left_handed = false,
    middle_button_emulation = false,
}

K.mouse_defaults = {
    enabled = true,
    natural_scroll = false,
    scroll_factor = 1,
    sensitivity = 0,
    accel_profile = "adaptive",
    left_handed = false,
    middle_button_emulation = false,
}

-- Is bit number `bit` set in a bitmap from /proc/bus/input/devices, such as
-- "e520 10000 0 0 0 0" (64-bit words, the highest first)?
local function has_bit(bitmap, bit)
    local words = {}
    for w in tostring(bitmap):gmatch("%x+") do table.insert(words, w) end
    local word = words[#words - bit // 64]
    if not word then return false end
    local digit_at = #word - (bit % 64) // 4
    if digit_at < 1 then return false end
    local digit = tonumber(word:sub(digit_at, digit_at), 16)
    return (digit & (1 << (bit % 4))) ~= 0
end

K.input_devices_file = "/proc/bus/input/devices"

-- Touchpads and mice the kernel knows about: { name, vendor, product (four
-- hex digits), kind = "touchpad" or "mouse", clickpad, button }.
--  * a touchpad tracks fingers (BTN_TOOL_FINGER) and is not a touch screen
--    (INPUT_PROP_DIRECT); a clickpad is one you press down to click
--    (INPUT_PROP_BUTTONPAD), like a MacBook's
--  * button: it has a left button (BTN_LEFT), clickpads included
--  * a mouse moves (REL_X and REL_Y) and has a left button
local function pointer_devices()
    local list = {}
    local f = io.open(K.input_devices_file, "r")
    if not f then return list end
    local dev = {}
    local function finish()
        if dev.name and dev.key then
            local prop = dev.prop or "0"
            dev.button = has_bit(dev.key, 0x110)
            if has_bit(dev.key, 0x145) and not has_bit(prop, 1) then
                dev.kind = "touchpad"
                dev.clickpad = has_bit(prop, 2)
            elseif dev.rel and has_bit(dev.rel, 0) and has_bit(dev.rel, 1) and dev.button then
                dev.kind = "mouse"
            end
            if dev.kind then table.insert(list, dev) end
        end
        dev = {}
    end
    for line in f:lines() do
        if line:match("^%s*$") then finish() end
        local vendor, product = line:match("^I:.*Vendor=(%x+) Product=(%x+)")
        if vendor then
            dev.vendor = string.format("%04x", tonumber(vendor, 16))
            dev.product = string.format("%04x", tonumber(product, 16))
        end
        dev.name = line:match('^N: Name="(.*)"%s*$') or dev.name
        dev.key = line:match("^B: KEY=(.*)$") or dev.key
        dev.rel = line:match("^B: REL=(.*)$") or dev.rel
        dev.prop = line:match("^B: PROP=(.*)$") or dev.prop
    end
    finish()
    f:close()
    return list
end

-- Kirkus's "Physical clicks: Ignore" (for a touchpad click that is stuck or
-- broken) tells libinput to drop the touchpad's clicks, in every session,
-- Kirkshell too: tapping is the only way to click then, so it stays on.
K.libinput_quirks_file = "/etc/libinput/local-overrides.quirks"
K.kirkus_clicks_tool = "/usr/local/bin/kirk-touchpad-clicks-apply"

local function ignored_clicks()
    local ids, all = {}, false
    local f = io.open(K.libinput_quirks_file, "r")
    if not f then return ids, all end
    for line in f:lines() do
        if line:match("^# >>> kirkus: ignore physical touchpad clicks") then all = true end
        local id = line:match("^# >>> kirkus: ignore the physical clicks of touchpad (%x+:%x+)%s*$")
        if id then ids[id:lower()] = true end
    end
    f:close()
    return ids, all
end

local function exists(path)
    local f = io.open(path, "r")
    if f then f:close() end
    return f ~= nil
end

-- Where Kirkshell Settings finds the touchpads and mice and their settings
local runtime = os.getenv("XDG_RUNTIME_DIR")
if not runtime or runtime == "" then runtime = "/tmp" end
K.input_state_file = runtime .. "/kirkshell-input.json"

-- The names Hyprland gave the touchpads and mice plugged in now. It names a
-- device like the kernel does, in small letters with dashes, and adds "-1",
-- "-2"... to a name another device already has: some trackpads show up as
-- two devices with one name.
local function hyprland_pointers()
    local names = {}
    local ok, list = pcall(function() return hl.get_devices and hl.get_devices() end)
    if not ok or type(list) ~= "table" then return names end
    for _, dev in ipairs(list) do
        local fine, kind, name = pcall(function() return dev.type, dev.name end)
        if fine and kind == "pointer" and type(name) == "string" then table.insert(names, name) end
    end
    table.sort(names)
    return names
end

local applied_for -- the devices the settings were last applied for

local function copy(t)
    local c = {}
    for k, v in pairs(t) do c[k] = v end
    return c
end

-- Apply the saved mouse and touchpad settings, plus what Plasma does without
-- being told: Apple touchpads click with two fingers for a right click
-- (libinput's own choice for them; Hyprland would use the bottom corner
-- instead), and a touchpad without a button taps to click. Runs when
-- Hyprland starts, when a touchpad or mouse is plugged in and whenever
-- Kirkshell Settings changes something; also writes down what each device
-- is set to.
function kirkshell.apply_input_devices()
    local json = require("kirkshell.json")
    local pointers = hyprland_pointers()
    applied_for = table.concat(pointers, "\n")

    -- Saved settings by Hyprland's device name. Several can have the same
    -- name (another model with the same name, an old one): a device that is
    -- plugged in gets the ones saved for its own vendor and product, like
    -- in Plasma.
    local devices, exact = {}, {}
    for _, e in ipairs(kde.pointer_devices()) do
        local name = e.settings.name
        devices[name] = devices[name] or e.settings
        exact[(e.vendor or "") .. ":" .. (e.product or "") .. ":" .. name] = e.settings
    end

    local ignored, ignore_all = ignored_clicks()
    local found = pointer_devices()
    -- touchpads first: a trackpad can also show up as a mouse of the same
    -- name, which is the same thing and shares its settings
    for i, dev in ipairs(found) do dev.order = i end
    table.sort(found, function(a, b)
        if a.kind ~= b.kind then return a.kind == "touchpad" end
        return a.order < b.order
    end)
    local present, touchpad_ids = {}, {}
    local report = json.array()
    for _, dev in ipairs(found) do
        local name = kde.device_name(dev.name)
        local numbers = (tonumber(dev.vendor, 16) or "") .. ":" .. (tonumber(dev.product, 16) or "") .. ":"
        local saved = exact[numbers .. name] or devices[name] or { name = name }
        local d = copy(saved)
        local id = (dev.vendor or "") .. ":" .. (dev.product or "")
        local clicks_ignored = false
        local defaults = copy(dev.kind == "touchpad" and K.touchpad_defaults or K.mouse_defaults)
        if dev.kind == "touchpad" then
            defaults.tap_to_click = not dev.button
            if dev.vendor == "05ac" or dev.vendor == "004c" then defaults.clickfinger_behavior = true end
            if d.clickfinger_behavior == nil and defaults.clickfinger_behavior then
                d.clickfinger_behavior = true
            end
            if d.tap_to_click == nil and defaults.tap_to_click then d.tap_to_click = true end
            clicks_ignored = ignore_all or ignored[id] == true
            if clicks_ignored then d.tap_to_click = true end
        end
        if present[name] then
            -- another device of the same name, already set up
            for k, v in pairs(d) do
                if devices[name][k] == nil then devices[name][k] = v end
            end
        else
            present[name] = true
            devices[name] = d
        end

        local now = {}
        for k, v in pairs(defaults) do
            if d[k] ~= nil then now[k] = d[k] else now[k] = v end
        end
        if type(now.drag_lock) == "number" then now.drag_lock = now.drag_lock ~= 0 end
        local saved_keys = json.array()
        for k in pairs(saved) do
            if k ~= "name" then table.insert(saved_keys, k) end
        end
        table.sort(saved_keys)
        local key = id .. ":" .. name
        if dev.kind == "touchpad" then touchpad_ids[key] = true end
        if not (dev.kind == "mouse" and touchpad_ids[key]) then
            table.insert(report, {
                name = dev.name,
                id = name,
                kind = dev.kind,
                vendor = tonumber(dev.vendor, 16) or 0,
                product = tonumber(dev.product, 16) or 0,
                clickpad = dev.clickpad == true,
                clicks_ignored = clicks_ignored,
                settings = now,
                saved = saved_keys,
            })
        end
    end

    -- the names Hyprland added a number to get the same settings
    for _, hname in ipairs(pointers) do
        if not present[hname] then
            local base = hname:match("^(.+)%-%d+$")
            if base and present[base] then
                local d = copy(devices[base])
                d.name = hname
                devices[hname] = d
            end
        end
    end

    for _, d in pairs(devices) do
        local count = 0
        for key in pairs(d) do
            if key ~= "name" then count = count + 1 end
        end
        if count > 0 then hl.device(d) end
    end

    json.write(K.input_state_file, {
        devices = report,
        kirkus_clicks = exists(K.kirkus_clicks_tool),
    })
    return hl.dsp.no_op()
end

kirkshell.apply_input_devices()

-- Again once Hyprland has found the devices (it starts after reading its
-- config), and when one is plugged in or out: Hyprland has no event for
-- that, so look every two seconds whether its list changed (it only asks
-- Hyprland; no files are read unless something changed).
local function watch_devices()
    hl.timer(function()
        if table.concat(hyprland_pointers(), "\n") ~= applied_for then
            kirkshell.apply_input_devices()
        end
    end, { timeout = 2000, type = "repeat" })
end
-- (The timer only once Hyprland runs: when it just checks the config,
-- `Hyprland --verify-config`, a timer makes it crash on the way out.)
if #(hl.get_monitors() or {}) > 0 then
    watch_devices() -- the config was reloaded
end
hl.on("hyprland.start", function()
    kirkshell.apply_input_devices()
    watch_devices()
end)

-- Swipe three or four fingers sideways to change virtual desktop (up and
-- down open and close the window overview: kirkshell/overview.lua).
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
hl.gesture({ fingers = 4, direction = "horizontal", action = "workspace" })
