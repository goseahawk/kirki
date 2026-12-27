-- Runs Kirkshell's Hyprland config against a pretend Hyprland and checks
-- what it does: touchpads, title bars, screens and the lid, quick tiling,
-- maximizing, shortcuts.
--   lua tests/config-test.lua        (Lua 5.5, from the repository folder)

local repo = arg and arg[0] and arg[0]:match("^(.*)/tests/[^/]*$") or "."
local tmp = os.tmpname()
os.remove(tmp)
os.execute("mkdir -p '" .. tmp .. "'")

local failures, checks = 0, 0
local function check(cond, what)
    checks = checks + 1
    if not cond then
        failures = failures + 1
        print("FAIL: " .. what)
    end
end

local function write(path, text)
    os.execute("mkdir -p '" .. path:match("^(.*)/[^/]*$") .. "'")
    local f = assert(io.open(path, "w"))
    f:write(text)
    f:close()
end

-- Files the config reads from the system, redirected to test copies
local fake_files = {}
local real_open = io.open
io.open = function(path, mode)
    if fake_files[path] ~= nil then
        if fake_files[path] == false then return nil, "missing" end
        return real_open(fake_files[path], mode)
    end
    return real_open(path, mode)
end
local real_popen = io.popen
-- what `systemctl --user is-active kirkshell-lid.service` says, and how often it was asked
local lid_service = { state = "inactive", asked = 0 }
io.popen = function(cmd, mode)
    if cmd:match("/proc/acpi/button/lid") then
        return real_popen("cat '" .. (fake_files["lid"] or "/dev/null") .. "' 2>/dev/null", mode)
    end
    if cmd:match("^systemctl %-%-user is%-active kirkshell%-lid%.service") then
        lid_service.asked = lid_service.asked + 1
        return real_popen("echo " .. lid_service.state, mode)
    end
    return real_popen(cmd, mode)
end

local env = {
    HOME = tmp .. "/home",
    XDG_CONFIG_HOME = tmp .. "/home/.config",
    XDG_STATE_HOME = tmp .. "/home/.local/state",
    XDG_RUNTIME_DIR = tmp .. "/run",
}
os.execute("mkdir -p '" .. tmp .. "/run'")
local real_getenv = os.getenv
os.getenv = function(name)
    if env[name] ~= nil then return env[name] or nil end
    if name == "XDG_CONFIG_DIRS" then return tmp .. "/etc-xdg" end
    return real_getenv(name)
end

package.path = repo .. "/hypr/?.lua;?.lua;" .. package.path

-- The pretend Hyprland -------------------------------------------------------

local H -- what the config did, reset for each load

local function dispatcher(name)
    return function(args) return { dsp = name, args = args } end
end
local function namespace(prefix)
    return setmetatable({}, {
        __index = function(t, k)
            local v = dispatcher(prefix .. k)
            rawset(t, k, v)
            return v
        end,
    })
end

-- With state.live, dispatches change the pretend windows the way Hyprland
-- would: tags, size and place, full screen and maximized.
local function apply(state, d)
    local a = type(d) == "table" and d.args or nil
    if type(a) ~= "table" then return end
    local w = a.window or state.active_window
    if not w then return end
    local fs = w.fullscreen or 0
    if d.dsp == "window.tag" then
        w.tags = w.tags or {}
        local t, mode = a.tag, "toggle"
        if t:sub(1, 1) == "+" then t, mode = t:sub(2), "set" elseif t:sub(1, 1) == "-" then t, mode = t:sub(2), "unset" end
        local at
        for i, x in ipairs(w.tags) do if x == t then at = i end end
        if at and mode ~= "set" then
            table.remove(w.tags, at)
        elseif not at and mode ~= "unset" then
            table.insert(w.tags, t)
        end
    elseif d.dsp == "window.resize" and a.x and fs == 0 then
        w.size = { x = a.x, y = a.y }
    elseif d.dsp == "window.move" and a.x and fs == 0 then
        w.at = { x = a.x, y = a.y }
    elseif d.dsp == "window.fullscreen" then
        local mode = a.mode == "maximized" and 1 or 2
        local on = fs == mode
        if (a.action == "set" and on) or (a.action == "unset" and not on) then return end
        local m = w.monitor or {}
        local r = m.reserved or {}
        local area = { x = (m.x or 0) + (r.left or 0), y = (m.y or 0) + (r.top or 0),
                       w = (m.width or 0) - (r.left or 0) - (r.right or 0), h = (m.height or 0) - (r.top or 0) - (r.bottom or 0) }
        if not on then
            -- Hyprland remembers a floating window's size (not its place), a
            -- tiled one's tile
            if fs == 0 then
                if w.floating then w.floating_size = w.size else w.saved = { at = w.at, size = w.size } end
            end
            w.fullscreen = mode
            if mode == 1 then
                w.at, w.size = { x = area.x, y = area.y }, { x = area.w, y = area.h }
            else
                w.at, w.size = { x = m.x or 0, y = m.y or 0 }, { x = m.width or 0, y = m.height or 0 }
            end
        else
            w.fullscreen = 0
            if w.floating then
                -- back at that size, in the middle of the screen
                local s = w.floating_size or w.size
                w.at, w.size = { x = math.floor(area.x + (area.w - s.x) / 2), y = math.floor(area.y + (area.h - s.y) / 2) }, s
            elseif w.saved then
                w.at, w.size, w.saved = w.saved.at, w.saved.size, nil
            end
        end
        for _, fn in ipairs(H.events["window.fullscreen"] or {}) do fn(w) end
    end
end

local function new_hl(state)
    local hl = {}
    hl.version = function() return "0.57.2" end
    hl.config = function(t) table.insert(H.config, t) end
    hl.monitor = function(t) table.insert(H.monitors, t) end
    hl.window_rule = function(t) table.insert(H.window_rules, t); return t end
    hl.layer_rule = function(t) table.insert(H.layer_rules, t); return t end
    hl.workspace_rule = function(t) return t end
    hl.bind = function(keys, fn, opts)
        H.binds[keys] = { fn = fn, opts = opts }
        table.insert(H.all_binds, { keys = keys, fn = fn, opts = opts or {}, submap = H.defining })
    end
    hl.unbind = function() end
    hl.define_submap = function(name, fn) H.defining = name; fn(); H.defining = nil end
    hl.is_key_down = function(key) return H.keys[key] ~= nil end
    hl.on = function(event, fn)
        H.events[event] = H.events[event] or {}
        table.insert(H.events[event], fn)
    end
    hl.device = function(t) H.devices[t.name] = t end
    hl.timer = function(fn, opts)
        local t = { fn = fn, opts = opts, enabled = true }
        t.set_enabled = function(self, on) self.enabled = on end
        table.insert(H.timers, t)
        return t
    end
    hl.get_layers = function(filter)
        local list = {}
        for _, l in ipairs(state.layers or {}) do
            if not filter or not filter.namespace or l.namespace == filter.namespace then table.insert(list, l) end
        end
        return list
    end
    hl.get_devices = function() return state.devices or {} end
    hl.gesture = function(t) table.insert(H.gestures, t) end
    hl.curve = function() end
    hl.animation = function() end
    hl.exec_cmd = function(cmd) table.insert(H.exec, cmd) end
    hl.dispatch = function(d)
        table.insert(H.dispatched, d)
        if d.dsp == "submap" then H.submap = d.args ~= "reset" and d.args or nil end
        if state.live then apply(state, d) end
    end
    hl.get_monitors = function() return state.monitors or {} end
    hl.get_active_monitor = function() return (state.monitors or {})[1] end
    hl.get_active_window = function() return state.active_window end
    hl.get_window = function(sel)
        for _, w in ipairs(state.windows or {}) do
            if sel == "address:" .. w.address then return w end
        end
        if state.live then return nil end
        return state.active_window
    end
    hl.get_windows = function() return state.live and state.windows or {} end
    hl.get_workspaces = function() return {} end
    hl.get_active_workspace = function() return { id = 1, special = false } end
    hl.dsp = namespace("")
    hl.dsp.window = namespace("window.")
    hl.dsp.no_op = function() return { dsp = "no_op" } end
    hl.plugin = {
        load = function(path) table.insert(H.plugins, path) end,
    }
    -- the kirkshell-minimize plugin's functions
    hl.plugin.kirkshell = state.kirkshell
    if state.hyprbars then
        hl.plugin.hyprbars = {
            add_button = function(t) table.insert(H.buttons, t) end,
            set_title = function() end,
        }
    end
    return hl
end

-- Load the whole config the way Hyprland does: a fresh state each time.
local function load_config(state)
    H = { config = {}, monitors = {}, window_rules = {}, binds = {}, events = {}, devices = {},
          exec = {}, dispatched = {}, plugins = {}, buttons = {}, timers = {}, gestures = {}, layer_rules = {},
          all_binds = {}, keys = {} }
    for name in pairs(package.loaded) do
        if name:match("^kirkshell") or name:match("hyprland$") then package.loaded[name] = nil end
    end
    _G.hl = new_hl(state or {})
    _G.kirkshell = nil
    local ok, err = pcall(dofile, repo .. "/hypr/hyprland.lua")
    check(ok, "config loads: " .. tostring(err))
    return H
end

local function config_value(path)
    -- last value set for a dotted path such as "general.gaps_out"
    local found
    for _, t in ipairs(H.config) do
        local v = t
        for part in path:gmatch("[^.]+") do
            if type(v) ~= "table" then v = nil break end
            v = v[part]
        end
        if v ~= nil then found = v end
    end
    return found
end

local function rule_named(name)
    for _, r in ipairs(H.window_rules) do
        if r.name == name then return r end
    end
end

local function monitor(name, desc, enabled, extra)
    local m = { name = name, description = desc, enabled = enabled ~= false, x = 0, y = 0,
                width = 1440, height = 900, scale = 1, transform = 0,
                reserved = { top = 0, right = 0, bottom = 44, left = 0 } }
    for k, v in pairs(extra or {}) do m[k] = v end
    return m
end

local function fire(event, ...)
    for _, fn in ipairs(H.events[event] or {}) do fn(...) end
end

local function rules_for(output)
    local list = {}
    for _, r in ipairs(H.monitors) do
        if r.output == output then table.insert(list, r) end
    end
    return list
end
local function last_rule_for(output)
    local list = rules_for(output)
    return list[#list]
end

-- 1. A plain start ------------------------------------------------------------
load_config({})
check(rule_named("kirkshell-float") ~= nil, "windows float by default")
check(config_value("general.float_gaps") == 8, "maximized windows float with the panel's gap round them")
check(rule_named("kirkshell-maximized") == nil, "and keep their round corners")
check(#H.plugins == 0, "no title bar plugin loaded when none is built")
check(H.binds["switch:on:Lid Switch"] ~= nil and H.binds["switch:on:Lid Switch"].opts.locked, "lid close is bound, also when locked")
check(H.binds["switch:off:Lid Switch"] ~= nil, "lid open is bound")
check(H.binds["SUPER + Left"] ~= nil, "Meta+Left is bound")
check(H.binds["SUPER + T"] ~= nil and H.binds["SUPER + T"].opts.description == "Float or tile window", "Meta+T tiles or floats a window")
for _, key in ipairs({ "SUPER + Super_L", "SUPER + Super_R" }) do
    local b = H.binds[key]
    check(b and b.opts.release and b.fn.dsp == "global" and b.fn.args == "kirkshell:launcher-key",
          key .. ": Meta on its own opens the launcher when let go")
end
check(H.binds["SUPER + P"] and H.binds["SUPER + P"].fn.args == "kirkshell:display-settings"
      and not H.binds["SUPER + P"].opts.release, "Meta+P opens the Displays page of Kirkshell Settings")
-- `Hyprland --verify-config` crashes on the way out if the config makes a
-- timer: none while Hyprland has no screens (it is only checking the config)
for _, event in ipairs({ "config.reloaded", "layer.opened", "monitor.layout_changed" }) do fire(event, {}) end
check(#H.timers == 0, "no timers while Hyprland only checks the config")
-- the file manager and terminal chosen in Kirkshell Settings
for key, cmd in pairs({ ["SUPER + E"] = "files", ["CTRL + ALT + T"] = "terminal" }) do
    local b = H.binds[key]
    local ran = b and type(b.fn) == "function" and (b.fn() or true) and H.exec[#H.exec]
    check(ran and ran:match("/bin/kirkshell' " .. cmd .. "$"), key .. " opens the chosen " .. cmd)
end

-- 2. Tiling instead ------------------------------------------------------------
write(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json", '{ "tiling": true, "desktops": 3 }')
load_config({})
check(rule_named("kirkshell-float") == nil, "tiling setting: windows do not all float")
check(rule_named("kirkshell-no-maximize-requests") ~= nil, "tiling setting: maximize requests ignored")
check(kirkshell.desktops == 3, "desktops setting read")
H.dispatched = {}
H.binds["CTRL + F3"].fn()
check(#H.dispatched == 1 and H.dispatched[1].dsp == "focus" and H.dispatched[1].args.workspace == 3,
      "Ctrl+F3 goes to desktop 3 of 3")
H.dispatched = {}
H.binds["CTRL + F4"].fn()
H.binds["SUPER + SHIFT + 4"].fn()
check(#H.dispatched == 0, "Ctrl+F4 and Meta+Shift+4 do nothing with 3 desktops")
H.binds["SUPER + SHIFT + 2"].fn()
check(#H.dispatched == 1 and H.dispatched[1].dsp == "window.move" and H.dispatched[1].args.workspace == 2,
      "Meta+Shift+2 takes the window to desktop 2")
os.remove(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json")
-- one desktop unless you choose more; the old default of 4 counts as unchosen
for _, t in ipairs({ { '{}', 1 }, { '{ "desktops": 4, "settingsVersion": 1 }', 1 },
                     { '{ "desktops": 4 }', 1 }, { '{ "desktops": 4, "settingsVersion": 2 }', 4 },
                     { '{ "desktops": 2, "settingsVersion": 1 }', 2 } }) do
    write(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json", t[1])
    load_config({})
    check(kirkshell.desktops == t[2], t[1] .. ": " .. t[2] .. " desktop(s)")
end
os.remove(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json")

-- Maximized windows edge to edge instead
write(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json", '{ "floatingMaximized": false }')
load_config({})
check(config_value("general.float_gaps") == 0 and config_value("general.gaps_out") == 0,
      "floatingMaximized off: no gaps round maximized windows")
check(rule_named("kirkshell-maximized") ~= nil, "floatingMaximized off: square corners when maximized")
os.remove(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json")

-- The look: round corners, blur behind the panel and pop-ups, and a faint
-- outline round windows; no blur with Reduce transparency, and the outline in
-- the accent color when asked for
load_config({})
check(require("kirkshell.kde").colors().accent == "9b6ef3", "purple is the accent color to start with")
local accent_color = "rgb(" .. require("kirkshell.kde").colors().accent .. ")"
check(config_value("decoration.rounding") == 12, "round corners")
check(config_value("decoration.blur.enabled") == true, "blur behind the panel and pop-ups")
check(config_value("general.col.active_border") ~= accent_color, "a faint outline round windows")
check(config_value("decoration.blur.brightness") == 0.5, "dark mode: what is behind the panel is dimmed")
write(env.XDG_CONFIG_HOME .. "/kdeglobals", [[
[Colors:Selection]
BackgroundNormal=117,87,181

[Colors:Window]
BackgroundNormal=243,239,230

[General]
AccentColor=155,110,243
]])
load_config({})
check(config_value("decoration.blur.brightness") == 1.0, "light mode: it is not")
check(config_value("group.groupbar.col.active") == "rgb(7557b5)", "grouped windows: the color KDE puts behind selected words")
os.remove(env.XDG_CONFIG_HOME .. "/kdeglobals")
write(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json", '{ "reduceTransparency": true, "accentBorder": true }')
load_config({})
check(config_value("decoration.blur.enabled") == false, "Reduce transparency: no blur")
check(config_value("general.col.active_border") == accent_color, "accentBorder: windows outlined in the accent color")
os.remove(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json")

-- 3. Touchpads -------------------------------------------------------------------
write(tmp .. "/proc-input", [[
I: Bus=0003 Vendor=05ac Product=0291 Version=0111
N: Name="Apple Inc. Apple Internal Keyboard / Trackpad"
P: Phys=usb-0000:00:14.0-5/input0
H: Handlers=sysrq kbd leds event4
B: PROP=0
B: EV=120013
B: KEY=10000 0 0 0 1007b00011007 ff9f207ac14057ff febeffdfffefffff fffffffffffffffe

I: Bus=0003 Vendor=05ac Product=0291 Version=0111
N: Name="bcm5974"
P: Phys=usb-0000:00:14.0-5/input2
H: Handlers=event7 mouse0
B: PROP=5
B: EV=b
B: KEY=e520 10000 0 0 0 0
B: ABS=663800013000003

I: Bus=0011 Vendor=0002 Product=0007 Version=01b1
N: Name="SynPS/2 Synaptics TouchPad"
H: Handlers=mouse1 event8
B: PROP=5
B: EV=b
B: KEY=e520 10000 0 0 0 0
B: ABS=660800011000003

I: Bus=0018 Vendor=04f3 Product=2a1c Version=0100
N: Name="ELAN, Inc. Touchscreen"
H: Handlers=event9
B: PROP=2
B: EV=b
B: KEY=400 0 0 0 0 0
B: ABS=3273800000000003

I: Bus=0003 Vendor=046d Product=c52b Version=0111
N: Name="Logitech USB Receiver"
H: Handlers=sysrq kbd leds event5
B: PROP=0
B: EV=12001f
B: KEY=3f000303ff 0 0 483ffff17aff32d bfd4444600000000 1 130ff38b17c007 ffff7bfad9415fff ffbeffdfffefffff fffffffffffffffe
B: REL=1040

I: Bus=0003 Vendor=046d Product=4082 Version=0111
N: Name="Logitech MX Master 3"
H: Handlers=event6 mouse2
B: PROP=0
B: EV=17
B: KEY=ffff0000 0 0 0 0
B: REL=1943

I: Bus=0019 Vendor=0000 Product=0005 Version=0000
N: Name="Lid Switch"
H: Handlers=event0
B: PROP=0
B: EV=21
B: SW=1

I: Bus=0003 Vendor=05ac Product=0324 Version=0110
N: Name="Apple Inc. Magic Trackpad"
P: Phys=usb-0000:00:14.0-2/input0
H: Handlers=event11 mouse4
B: PROP=0
B: EV=17
B: KEY=70000 0 0 0 0
B: REL=103

I: Bus=0003 Vendor=05ac Product=0324 Version=0110
N: Name="Apple Inc. Magic Trackpad"
P: Phys=usb-0000:00:14.0-2/input1
H: Handlers=event10 mouse3
B: PROP=5
B: EV=1b
B: KEY=e520 10000 0 0 0 0
B: ABS=663800013000003

I: Bus=0018 Vendor=1234 Product=5678 Version=0100
N: Name="Buttonless Touchpad"
H: Handlers=event12 mouse5
B: PROP=1
B: EV=b
B: KEY=e420 0 0 0 0 0
B: ABS=660800011000003
]])
write(tmp .. "/quirks", [[
# >>> kirkus: ignore the physical clicks of touchpad 05ac:0291
[kirkus ignore clicks 05ac:0291]
MatchUdevType=touchpad
MatchVendor=0x05AC
MatchProduct=0x0291
AttrEventCode=-BTN_LEFT;-BTN_RIGHT;-BTN_MIDDLE;
# <<< kirkus
]])
write(env.XDG_CONFIG_HOME .. "/kcminputrc", [[
[Libinput][1452][627][bcm5974]
NaturalScroll=false
LeftHanded=true
PointerAcceleration=-0.900

[Libinput][1452][657][bcm5974]
NaturalScroll=true
TapToClick=false
PointerAcceleration=0.400
ScrollMethod=1

[Libinput][1267][10780][ELAN, Inc. Touchpad]
TapToClick=true
TapDragLock=true
]])
fake_files["/proc/bus/input/devices"] = tmp .. "/proc-input"
fake_files["/etc/libinput/local-overrides.quirks"] = tmp .. "/quirks"
local hypr_devices = {
    { type = "keyboard", name = "apple-inc.-apple-internal-keyboard-/-trackpad" },
    { type = "pointer", name = "bcm5974" },
    { type = "pointer", name = "apple-inc.-magic-trackpad" },
    { type = "pointer", name = "apple-inc.-magic-trackpad-1" },
    { type = "switch", name = "Lid Switch" },
}
load_config({ devices = hypr_devices })
local pad = H.devices["bcm5974"]
check(pad ~= nil, "MacBook touchpad gets settings")
if pad then
    check(pad.tap_to_click == true, "ignored physical clicks keep tap to click on")
    check(pad.natural_scroll == true, "Plasma's natural scrolling carried over")
    check(pad.clickfinger_behavior == true, "Apple touchpad: two-finger click is a right click")
    check(math.abs((pad.sensitivity or 0) - 0.4) < 1e-9, "pointer speed carried over")
    check(pad.scroll_method == "2fg", "scroll method carried over")
    check(pad.left_handed == nil, "settings saved for another touchpad of the same name are left out")
end
check(H.devices["synps/2-synaptics-touchpad"] == nil, "other touchpads keep the defaults")
check(config_value("input.touchpad.tap_to_click") == false, "like Plasma, touchpads with a button don't tap unless told to")
local magic = H.devices["apple-inc.-magic-trackpad"]
check(magic and magic.clickfinger_behavior == true and magic.tap_to_click == nil,
      "Magic Trackpad with nothing saved: two-finger right click, no tapping")
local magic1 = H.devices["apple-inc.-magic-trackpad-1"]
check(magic1 and magic1.clickfinger_behavior == true, "the same settings for the name Hyprland added a number to")
check(H.devices["apple-inc.-magic-trackpad-2"] == nil and H.devices["bcm5974-1"] == nil, "no settings for names Hyprland doesn't use")
check(H.devices["buttonless-touchpad"] and H.devices["buttonless-touchpad"].tap_to_click == true,
      "a touchpad without a button taps to click")
check(H.devices["elan--inc.-touchscreen"] == nil, "touch screens are not touchpads")
local elan = H.devices["elan--inc.-touchpad"]
check(elan ~= nil and elan.tap_to_click == true and elan.drag_lock == 1, "names with commas match Hyprland's")
check(H.devices["apple-inc.-apple-internal-keyboard-/-trackpad"] == nil, "keyboards are left alone")
check(H.devices["logitech-mx-master-3"] == nil, "a mouse without saved settings keeps Hyprland's defaults")

-- what Kirkshell Settings is told about them
local json = require("kirkshell.json")
local state = json.read(env.XDG_RUNTIME_DIR .. "/kirkshell-input.json")
check(type(state) == "table" and type(state.devices) == "table", "touchpads and mice written down for Kirkshell Settings")
local by_name = {}
for _, d in ipairs(state and state.devices or {}) do by_name[d.name] = d end
local b = by_name["bcm5974"]
check(b and b.kind == "touchpad" and b.vendor == 1452 and b.product == 657 and b.clickpad == true,
    "the MacBook touchpad, with the numbers Plasma saves it under")
check(b and b.clicks_ignored == true and b.settings.tap_to_click == true, "its ignored clicks are reported")
check(b and b.settings.natural_scroll == true and b.settings.clickfinger_behavior == true
    and b.settings.disable_while_typing == true and b.settings.scroll_method == "2fg",
    "its settings: saved ones, Apple's two-finger click and Kirkshell's defaults")
check(b and table.concat(b.saved, ",") == "natural_scroll,scroll_method,sensitivity,tap_to_click", "which of them were saved")
local syn = by_name["SynPS/2 Synaptics TouchPad"]
check(syn and syn.kind == "touchpad" and syn.settings.tap_to_click == false and syn.settings.clickfinger_behavior == false
    and syn.settings.drag_lock == false and #syn.saved == 0, "a touchpad with nothing saved shows Plasma's defaults")
local mt = by_name["Apple Inc. Magic Trackpad"]
check(mt and mt.kind == "touchpad" and mt.vendor == 1452 and mt.product == 804 and mt.settings.tap_to_click == false
    and mt.settings.clickfinger_behavior == true, "the Magic Trackpad: no tapping, two-finger right click")
local mt_count = 0
for _, d in ipairs(state and state.devices or {}) do
    if d.name == "Apple Inc. Magic Trackpad" then mt_count = mt_count + 1 end
end
check(mt_count == 1, "a trackpad that also shows up as a mouse is listed once")
check(by_name["Buttonless Touchpad"] and by_name["Buttonless Touchpad"].settings.tap_to_click == true,
      "a touchpad without a button shows tapping on")
local mx = by_name["Logitech MX Master 3"]
check(mx and mx.kind == "mouse" and mx.id == "logitech-mx-master-3" and mx.settings.accel_profile == "adaptive"
    and mx.settings.tap_to_click == nil, "mice are found, with mouse settings only")
check(by_name["Logitech USB Receiver"] == nil, "a keyboard with a scroll wheel is not a mouse")
check(by_name["ELAN, Inc. Touchscreen"] == nil and by_name["Lid Switch"] == nil, "touch screens and switches are left out")
check(state and state.kirkus_clicks == false, "Kirkus's click tool is not there")

-- a mouse with settings saved (in Plasma or in Kirkshell Settings)
write(env.XDG_CONFIG_HOME .. "/kcminputrc", [[
[Libinput][1133][16514][Logitech MX Master 3]
PointerAccelerationProfile=1
PointerAcceleration=-0.250
NaturalScroll=true
ScrollFactor=0.5
]])
fake_files["/usr/local/bin/kirk-touchpad-clicks-apply"] = tmp .. "/proc-input"
load_config({})
local m = H.devices["logitech-mx-master-3"]
check(m and m.accel_profile == "flat" and m.natural_scroll == true and m.scroll_factor == 0.5
    and math.abs(m.sensitivity + 0.25) < 1e-9, "mouse settings applied")
state = json.read(env.XDG_RUNTIME_DIR .. "/kirkshell-input.json")
by_name = {}
for _, d in ipairs(state and state.devices or {}) do by_name[d.name] = d end
mx = by_name["Logitech MX Master 3"]
check(mx and mx.settings.accel_profile == "flat" and mx.settings.scroll_factor == 0.5, "and reported")
check(state and state.kirkus_clicks == true, "Kirkus's click tool found")
fake_files["/usr/local/bin/kirk-touchpad-clicks-apply"] = nil

-- applying again at run time (Kirkshell Settings changed something)
H.devices = {}
kirkshell.apply_input_devices()
check(H.devices["logitech-mx-master-3"] and H.devices["bcm5974"], "applying again sets every device again")

-- the Magic Trackpad with tapping turned off, under the name Hyprland uses
write(env.XDG_CONFIG_HOME .. "/kcminputrc", [[
[Libinput][1452][804][Apple Inc. Magic Trackpad]
TapToClick=false
NaturalScroll=true
]])
load_config({ devices = hypr_devices })
local m1 = H.devices["apple-inc.-magic-trackpad-1"]
check(m1 and m1.tap_to_click == false and m1.natural_scroll == true and m1.clickfinger_behavior == true,
      "its saved settings reach the name Hyprland added a number to")

-- plugged in later
check(#H.timers == 0, "no timer while Hyprland only reads its config (it would crash --verify-config)")
fire("hyprland.start")
check(#H.timers == 1 and H.timers[1].opts.timeout == 2000 and H.timers[1].opts.type == "repeat",
      "once Hyprland runs, looks for touchpads and mice plugged in every two seconds")
H.devices = {}
H.timers[1].fn()
check(next(H.devices) == nil, "nothing plugged in: nothing applied")
local more = {}
for _, d in ipairs(hypr_devices) do table.insert(more, d) end
table.insert(more, { type = "pointer", name = "logitech-mx-master-3" })
_G.hl.get_devices = function() return more end
H.timers[1].fn()
check(H.devices["apple-inc.-magic-trackpad-1"] ~= nil, "something plugged in: settings applied again")
H.devices = {}
H.timers[1].fn()
check(next(H.devices) == nil, "and only once")
H.devices = {}
fire("hyprland.start")
check(H.devices["apple-inc.-magic-trackpad"] ~= nil, "applied again once Hyprland has found the devices")
-- a config reload while Hyprland runs: the timer straight away
load_config({ devices = hypr_devices, monitors = { monitor("eDP-1", "Apple Computer Inc Color LCD") } })
check(#H.timers == 1, "after a config reload the timer starts straight away")

-- the old Kirkus setting (every touchpad)
write(tmp .. "/quirks", "# >>> kirkus: ignore physical touchpad clicks (System Settings > Touchpad Clicks)\n[x]\n# <<< kirkus\n")
load_config({})
check(H.devices["synps/2-synaptics-touchpad"] and H.devices["synps/2-synaptics-touchpad"].tap_to_click == true,
    "old Kirkus setting: every touchpad keeps tap to click")
fake_files["/etc/libinput/local-overrides.quirks"] = false
os.remove(env.XDG_CONFIG_HOME .. "/kcminputrc")

-- 4. Title bars ------------------------------------------------------------------
local plugin_dir = env.XDG_STATE_HOME .. "/kirkshell/plugins"
write(plugin_dir .. "/hyprbars.so", "\127ELF pretend")
write(plugin_dir .. "/hyprbars.version", "0.57.1\nold\n")
load_config({})
check(#H.plugins == 0, "a title bar plugin built for another Hyprland is not loaded")
write(plugin_dir .. "/hyprbars.version", "0.57.2\nkey\n")
load_config({})
check(H.plugins[1] == plugin_dir .. "/hyprbars.so", "the title bar plugin is loaded")
check(#H.buttons == 0, "buttons wait for the plugin")
-- the plugin reloads the config once it is in
load_config({ hyprbars = true })
check(#H.buttons == 3, "three title bar buttons")
if #H.buttons == 3 then
    check(H.buttons[1].action:match("kirkshell%.close%(%)"), "rightmost button closes")
    check(H.buttons[1].bg_color == "rgb(" .. require("kirkshell.kde").colors().accent .. ")", "close button in the accent color")
    check(H.buttons[2].action:match("kirkshell%.toggle_maximize%(%)"), "middle button maximizes")
    check(H.buttons[3].action:match("kirkshell%.minimize%(%)"), "left button minimizes")
end
check(config_value("plugin.hyprbars.bar_height") == 34, "title bar height set")
check(config_value("plugin.hyprbars.on_double_click"):match("toggle_maximize"), "double click maximizes")
local inactive = rule_named("kirkshell-title-inactive")
check(inactive and inactive.match.focus == false and inactive["hyprbars:title_color"], "background windows get a dim title")
check(kirkshell.frame.top == 35 and kirkshell.frame.side == 1, "frame size known for quick tiling")

-- Which windows get no title bar: the kirkshell-minimize plugin works it out
-- (from what each app asks for) and tags them; one rule reads the tag.
local told_title_bars
local tb_plugin = { title_bars = function(t) told_title_bars = t end }
local function has(list, x)
    for _, v in ipairs(list or {}) do if v == x then return true end end
    return false
end
load_config({ hyprbars = true, kirkshell = tb_plugin })
local tag_rule = rule_named("kirkshell-no-title-bar")
check(tag_rule and tag_rule.match.tag == "kirkshell-no-title-bar" and tag_rule["hyprbars:no_bar"] == true,
      "windows the plugin tags get no title bar")
check(rule_named("kirkshell-no-title-classes") == nil and rule_named("kirkshell-no-title-pip") == nil
      and rule_named("kirkshell-own-title-bars") == nil, "and no rules by class or title beside it")
check(told_title_bars and has(told_title_bars.helpers, "hyprland-share-picker")
      and has(told_title_bars.helper_titles, "Picture-in-Picture") and #told_title_bars.without == 0
      and #told_title_bars.with == 0 and #told_title_bars.without_matching == 0, "the plugin is told the helper windows")
check(kirkshell.has_title_bar({ class = "org.kde.kate", tags = {} })
      and not kirkshell.has_title_bar({ class = "org.kde.kate", tags = { "kirkshell-no-title-bar" } }),
      "the title bar test reads the tag")
do -- Meta+Print
    local state = { hyprbars = true, kirkshell = tb_plugin }
    load_config(state)
    local function picture_of(win)
        state.active_window = win
        H.exec = {}
        H.binds["SUPER + Print"].fn()
        return (H.exec[#H.exec] or ""):match("kirkshell' (.*)$")
    end
    local at, size = { x = 100, y = 134 }, { x = 640, y = 480 }
    check(picture_of({ class = "org.kde.kate", tags = {}, at = at, size = size, fullscreen = 0 })
          == "screenshot window 100,100 640x514", "a picture of a window has its title bar")
    check(picture_of({ class = "firefox", tags = { "kirkshell-no-title-bar" }, at = at, size = size, fullscreen = 0 })
          == "screenshot window 100,134 640x480", "one that draws its own is all in the window")
    check(picture_of({ class = "org.kde.kate", tags = {}, at = at, size = size, fullscreen = 2 })
          == "screenshot window 100,134 640x480", "and one in full screen has none")
    check(picture_of(nil) == "screenshot window", "without a window, Meta+Print takes the whole screen")
end
write(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json",
      '{ "withTitleBar": ["Firefox"], "noTitleBar": ["Code", "my.app (x)", 3] }')
load_config({ hyprbars = true, kirkshell = tb_plugin })
check(has(told_title_bars.with, "Firefox") and has(told_title_bars.without, "Code")
      and has(told_title_bars.without, "my.app (x)") and #told_title_bars.without == 2,
      "and the exceptions made in Kirkshell Settings")
kirkshell.no_title_bar("^(com\\.example\\..*)$")
check(has(told_title_bars.without_matching, "^(com\\.example\\..*)$") and rule_named("kirkshell-user-no-title-1") == nil,
      "kirkshell.no_title_bar() goes to the plugin too")
-- without the plugin (not built yet): a title bar for every app but the
-- helper windows, picture in picture and the apps given none in Kirkshell Settings
load_config({ hyprbars = true })
local by_class = rule_named("kirkshell-no-title-classes")
local inner = by_class and by_class["hyprbars:no_bar"] and by_class.match.class:match("^%(%?i%)%^%((.*)%)%$$")
local none = {}
for alt in (inner or ""):gmatch("[^|]+") do none[(alt:gsub("\\(.)", "%1"))] = alt end
check(none["hyprland-share-picker"] and none["code"] and none["my.app (x)"] == "my\\.app \\(x\\)" and not none["firefox"],
      "without the plugin: helper windows and apps given none, in small letters, dots matched as dots")
local pip = rule_named("kirkshell-no-title-pip")
check(pip and ("Picture-in-Picture"):match("^Picture%-in%-Picture$") and pip.match.title == "^(Picture-in-Picture|Picture in picture)$"
      and rule_named("kirkshell-no-title-bar") == nil, "and picture in picture")
check(not kirkshell.has_title_bar({ class = "Code" }) and kirkshell.has_title_bar({ class = "firefox" })
      and not kirkshell.has_title_bar({ class = "x", title = "Picture-in-Picture" }), "the title bar test agrees without the plugin")
kirkshell.no_title_bar("^(com\\.example\\..*)$")
check(rule_named("kirkshell-user-no-title-1") and rule_named("kirkshell-user-no-title-1").match.class == "^(com\\.example\\..*)$",
      "kirkshell.no_title_bar() makes a rule of its own without the plugin")
os.remove(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json")

write(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json", '{ "titleBars": false }')
load_config({})
check(#H.plugins == 0, "titleBars false: no plugin")
os.remove(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json")

-- Apps minimizing themselves: the kirkshell-minimize plugin passes their own
-- minimize button on as "window.minimize"
local function loaded(file)
    for _, p in ipairs(H.plugins) do
        if p == plugin_dir .. "/" .. file then return true end
    end
    return false
end
write(plugin_dir .. "/minimize-1a.so", "\127ELF pretend")
write(plugin_dir .. "/minimize.version", "0.57.1\nold\nsource 1a\n")
load_config({})
check(not loaded("minimize-1a.so") and not loaded("minimize.so"), "a minimize plugin built for another Hyprland is not loaded")
write(plugin_dir .. "/minimize.version", "0.57.2\nkey\nsource 1a\n")
write(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json", '{ "titleBars": false }')
load_config({})
check(loaded("minimize-1a.so") and #H.plugins == 1, "the minimize plugin loads with title bars off too")
-- (named after its source, so Hyprland swaps it for a new build as it
-- reloads its settings)
write(plugin_dir .. "/minimize-2b.so", "\127ELF pretend")
write(plugin_dir .. "/minimize.version", "0.57.2\nkey\nsource 2b\n")
load_config({})
check(loaded("minimize-2b.so") and #H.plugins == 1, "after an update the new build of the minimize plugin is loaded")
os.remove(plugin_dir .. "/minimize-1a.so")
os.remove(plugin_dir .. "/minimize-2b.so")
write(plugin_dir .. "/minimize.so", "\127ELF pretend")
load_config({})
check(loaded("minimize.so") and #H.plugins == 1, "a build from before the files were named so still loads")
os.remove(plugin_dir .. "/minimize.so")
load_config({})
check(#H.plugins == 0, "no minimize plugin loaded when its file is missing")
os.remove(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json")
os.remove(plugin_dir .. "/minimize.version")

local showing = { address = "0xabc", floating = true, workspace = { id = 1, name = "1" } }
load_config({ active_window = showing })
fire("window.minimize", showing, true)
check(H.dispatched[1] and H.dispatched[1].dsp == "window.move"
      and H.dispatched[1].args.workspace == "special:minimized", "an app's own minimize button minimizes it")
H.dispatched = {}
fire("window.minimize", showing, false)
check(#H.dispatched == 0, "an app can't take focus by asking to come back while showing")
local minimized = { address = "0xabc", floating = true, workspace = { id = -98, name = "special:minimized" } }
load_config({ active_window = minimized })
fire("window.minimize", minimized, false)
check(H.dispatched[1] and H.dispatched[1].dsp == "window.move" and H.dispatched[1].args.workspace == 1,
      "a minimized app can bring itself back")

-- The minimize animation: the panel draws it, and says when the window can go
do
    local mon = monitor("eDP-1", "Apple Computer Inc Color LCD")
    local dolphin = { address = "0xd01", floating = true, class = "org.kde.dolphin", title = "Home", fullscreen = 0,
                      at = { x = 100, y = 140 }, size = { x = 800, y = 600 }, workspace = { id = 1, name = "1" }, monitor = mon }
    local panel = { { namespace = "kirkshell-panel" } }
    local function only(kind)
        local list = {}
        for _, d in ipairs(H.dispatched) do
            if d.dsp == kind then table.insert(list, d) end
        end
        return list
    end
    load_config({ hyprbars = true, monitors = { mon }, active_window = dolphin, windows = { dolphin }, layers = panel })
    kirkshell.minimize()
    local ev = only("event")
    -- the window as seen: 35 of title bar and border on top, 1 at the sides and bottom
    check(#ev == 1 and ev[1].args == "kirkshell-minimize,1,0xd01,99,105,802,636,eDP-1,12",
          "minimizing tells the panel where the window is: " .. tostring(ev[1] and ev[1].args))
    check(#only("window.move") == 0, "and waits for the panel before the window goes")
    local wait = H.timers[#H.timers]
    check(wait and wait.opts.timeout == 800 and wait.opts.type == "oneshot", "but not for ever")
    kirkshell.minimize()
    check(#only("event") == 1, "minimizing again meanwhile does nothing")
    kirkshell.toggle("0xd01")
    check(#only("event") == 1 and #only("window.move") == 0, "nor does a click on the panel")
    H.dispatched = {}
    kirkshell.minimize_now("0xd01", 1, true)
    local props, moves = only("window.set_prop"), only("window.move")
    check(#props == 1 and props[1].args.prop == "no_anim" and props[1].args.value == "1",
          "the window goes without its own fade (the panel draws it going)")
    check(#moves == 1 and moves[1].args.workspace == "special:minimized", "once the panel is ready, the window goes")
    check(not wait.enabled, "and the wait is over")
    local back = H.timers[#H.timers]
    H.dispatched = {}
    back.fn()
    props = only("window.set_prop")
    check(back.opts.timeout == 300 and #props == 1 and props[1].args.value == "unset", "its animations come back after")

    -- the panel doesn't answer
    H.dispatched = {}
    kirkshell.minimize()
    wait = H.timers[#H.timers]
    wait.fn()
    moves = only("window.move")
    check(#moves == 1 and moves[1].args.workspace == "special:minimized" and #only("window.set_prop") == 0,
          "if the panel doesn't answer, the window goes anyway, with its fade")
    -- an answer to an older request
    kirkshell.minimize()
    H.dispatched = {}
    kirkshell.minimize_now("0xd01", 1, true)
    check(#only("window.move") == 0, "an old answer from the panel is ignored")
    kirkshell.minimize_now("0xd01", 3, false)
    check(#only("window.move") == 1 and #only("window.set_prop") == 0, "the panel can say: go, without the animation")

    -- no panel: straight away
    load_config({ hyprbars = true, monitors = { mon }, active_window = dolphin, windows = { dolphin } })
    kirkshell.minimize()
    check(#only("event") == 0 and #only("window.move") == 1, "without the panel, minimizing is at once")

    -- coming back
    local hidden = { address = "0xd02", floating = true, class = "firefox", title = "Firefox", fullscreen = 0,
                     at = { x = 200, y = 100 }, size = { x = 1000, y = 700 }, tags = { "kirkshell-no-title-bar" },
                     workspace = { id = -98, name = "special:minimized" }, monitor = mon }
    local tb = { title_bars = function() end }
    load_config({ hyprbars = true, kirkshell = tb, monitors = { mon }, active_window = dolphin, windows = { dolphin, hidden }, layers = panel })
    kirkshell.activate("0xd02")
    ev = only("event")
    -- Firefox draws its own title bar (the plugin tags it): just the border
    check(#ev == 1 and ev[1].args == "kirkshell-restore,1,0xd02,199,99,1002,702,eDP-1,12",
          "bringing a window back tells the panel first: " .. tostring(ev[1] and ev[1].args))
    check(#only("window.move") == 0 and #only("focus") == 0, "and waits for it")
    kirkshell.restore_now("0xd02", 1, true)
    moves = only("window.move")
    check(#only("window.set_prop") == 1 and #moves == 1 and moves[1].args.workspace == 1 and #only("focus") == 1,
          "then the window comes back, without its own fade, and gets the focus")
    -- onto another screen: the same place on it
    local dell = monitor("HDMI-A-1", "Dell", true, { x = 1440, width = 1920, height = 1080 })
    load_config({ hyprbars = true, kirkshell = tb, monitors = { dell, mon }, active_window = dolphin, windows = { dolphin, hidden }, layers = panel })
    kirkshell.activate("0xd02")
    ev = only("event")
    check(#ev == 1 and ev[1].args == "kirkshell-restore,1,0xd02,1639,99,1002,702,HDMI-A-1,12",
          "coming back on another screen: " .. tostring(ev[1] and ev[1].args))
    -- full screen: no frame, square corners
    local full = { address = "0xd03", floating = false, class = "mpv", title = "film", fullscreen = 2,
                   at = { x = 0, y = 0 }, size = { x = 1440, y = 900 }, workspace = { id = 1, name = "1" }, monitor = mon }
    load_config({ hyprbars = true, monitors = { mon }, active_window = full, windows = { full }, layers = panel })
    kirkshell.minimize()
    ev = only("event")
    check(#ev == 1 and ev[1].args == "kirkshell-minimize,1,0xd03,0,0,1440,900,eDP-1,0", "a full screen window: just itself")
end

-- 5. Screens and the lid ---------------------------------------------------------
local lid = tmp .. "/lid"
fake_files["/proc/acpi/button/lid/LID0/state"] = lid
fake_files["lid"] = lid
local laptop = monitor("eDP-1", "Apple Computer Inc Color LCD")
local dell = monitor("HDMI-A-1", "Dell Inc. DELL U2419H 7XKJ123", true, { x = 1440, width = 1920, height = 1080 })

-- lid open, both on: nothing to change
write(lid, "state:      open\n")
local state = { monitors = { laptop, dell } }
load_config(state)
check(#H.monitors == 1 and H.monitors[1].output == "", "lid open, nothing saved: only the default screen rule")

-- closing the lid turns the laptop screen off, the Dell stays on
H.binds["switch:on:Lid Switch"].fn()
local r = last_rule_for("eDP-1")
check(r and r.disabled == true, "lid closed with a screen connected: laptop screen off")
check(#rules_for("HDMI-A-1") == 0, "lid closed: the other screen is left as it is")

-- Hyprland then reports the laptop screen gone; nothing changes back
laptop.enabled = false
fire("monitor.removed", laptop)
check(last_rule_for("eDP-1").disabled == true, "laptop screen stays off while the lid is closed")

-- opening the lid brings it back
H.binds["switch:off:Lid Switch"].fn()
r = last_rule_for("eDP-1")
check(r and r.disabled == false and r.position == "auto", "lid opened: laptop screen back on")
laptop.enabled = true

-- the settings (re)loaded with the lid closed
write(lid, "state:      closed\n")
load_config({ monitors = { laptop, dell } })
r = last_rule_for("eDP-1")
check(r and r.disabled == true, "config (re)loaded with the lid closed: laptop screen off")

-- lid closed without another screen: laptop screen stays on (the computer sleeps)
load_config({ monitors = { laptop } })
check(#rules_for("eDP-1") == 0, "lid closed, no other screen: nothing changes")

-- The lid and sleep. logind puts the computer to sleep when the lid is
-- closed and it sees no monitor in use, but it doesn't count a monitor
-- whose picture is off. So Kirkshell holds it off the lid while a monitor
-- is in use (kirkshell-lid.service) and handles the lid itself.
local function lid_commands()
    local list = {}
    for _, c in ipairs(H.exec) do
        local verb = c:match("^systemctl %-%-user (%a+) kirkshell%-lid%.service$")
        if verb then table.insert(list, verb) end
    end
    return list
end
local function lid_command()
    local list = lid_commands()
    return list[#list]
end
local function released()
    for _, verb in ipairs(lid_commands()) do
        if verb == "stop" then return true end
    end
    return false
end

-- Hyprland starts: it reads its settings before it knows any screen
write(lid, "state:      open\n")
lid_service.asked = 0
state = { monitors = {} }
load_config(state)
check(#H.exec == 0 and lid_service.asked == 0, "nothing run or asked while Hyprland only reads its settings")
-- then the laptop screen and a monitor come up
state.monitors = { laptop }
fire("monitor.added", laptop)
check(#lid_commands() == 0 and lid_service.asked == 0, "the laptop screen alone: the lid stays logind's")
state.monitors = { laptop, dell }
fire("monitor.added", dell)
check(lid_command() == "start", "a monitor in use: Kirkshell holds the lid")
fire("hyprland.start")
check(lid_command() == "start" and not released(), "still held once Hyprland has started")

-- closing the lid: the laptop screen goes off and the computer stays awake,
-- whether the monitor's picture is on or off (turning a picture off is no
-- change of screens to Hyprland, and Kirkshell follows none)
H.exec = {}
H.binds["switch:on:Lid Switch"].fn()
check(last_rule_for("eDP-1").disabled == true and not released(), "lid closed with a monitor: laptop screen off, lid still held")
fire("monitor.removed", laptop) -- (the laptop screen turned off)
check(not released(), "laptop screen off: lid still held")

-- the monitor goes away (unplugged, or asleep and no longer reported);
-- Hyprland still lists it while it says so
fire("monitor.removed", dell)
r = last_rule_for("eDP-1")
check(r and r.disabled == true, "lid closed, monitor gone: laptop screen stays off")
check(not released(), "lid closed, monitor gone: the computer stays awake")
-- Hyprland then puts a screen of its own in its place: left alone
local stand_in = monitor("FALLBACK", "", true, { width = 1920, height = 1080 })
state.monitors = { laptop, stand_in }
fire("monitor.added", stand_in)
check(#rules_for("FALLBACK") == 0 and last_rule_for("eDP-1").disabled == true and not released(),
    "Hyprland's stand-in screen is left alone, laptop screen still off")

-- the monitor comes back
state.monitors = { laptop, stand_in, dell }
fire("monitor.added", dell)
check(last_rule_for("eDP-1").disabled == true and lid_command() == "start" and not released(),
    "monitor back: laptop screen off, lid held")
fire("monitor.removed", stand_in)
state.monitors = { laptop, dell }

-- the settings reloaded with a monitor in use: nothing to ask
lid_service.asked = 0
load_config(state)
check(lid_service.asked == 0 and lid_command() == "start", "settings reloaded with a monitor in use: lid held, nothing asked")

-- the monitor goes away again and the lid opens (Hyprland's stand-in screen
-- still there): the laptop screen comes on and the lid is logind's again
H.binds["switch:on:Lid Switch"].fn()
fire("monitor.removed", dell)
state.monitors = { laptop, stand_in }
fire("monitor.added", stand_in)
check(not released(), "monitor gone with the lid closed: still awake")
H.exec = {}
H.binds["switch:off:Lid Switch"].fn()
r = last_rule_for("eDP-1")
check(r and r.disabled == false, "lid opened without a monitor: laptop screen on")
check(lid_command() == "stop", "lid opened without a monitor: the lid is logind's again")
fire("monitor.removed", stand_in)
state.monitors = { laptop }

-- closing it now: logind puts the computer to sleep, as usual
H.exec = {}
H.binds["switch:on:Lid Switch"].fn()
check(#lid_commands() == 0, "lid closed without a monitor: left to logind")
check(last_rule_for("eDP-1").disabled == false, "lid closed without a monitor: laptop screen on until it sleeps")

-- a monitor plugged in and out with the lid open
H.binds["switch:off:Lid Switch"].fn()
state.monitors = { laptop, dell }
H.exec = {}
fire("monitor.added", dell)
check(lid_command() == "start", "lid open, monitor plugged in: lid held")
fire("monitor.removed", dell)
state.monitors = { laptop }
check(lid_command() == "stop", "lid open, monitor unplugged: the lid is logind's again")

-- the settings reloaded while kept awake with the lid closed and no monitor:
-- Kirkshell asks whether it holds the lid
state.monitors = { laptop, dell }
fire("monitor.added", dell)
H.binds["switch:on:Lid Switch"].fn()
fire("monitor.removed", dell)
state.monitors = { laptop }
write(lid, "state:      closed\n")
lid_service.state = "active"
lid_service.asked = 0
load_config(state)
check(lid_service.asked == 1, "settings reloaded with the lid closed and no monitor: asks once whether the lid is held")
r = last_rule_for("eDP-1")
check(r and r.disabled == true and not released(), "it is held: still awake, laptop screen off")
lid_service.state = "inactive"
load_config(state)
check(#rules_for("eDP-1") == 0 and not released(), "it isn't: laptop screen on, left to logind")
lid_service.state = "inactive"

-- a screen that only exists inside Hyprland (to share as a screen) isn't a monitor
local virtual = monitor("HEADLESS-2", "", true)
write(lid, "state:      open\n")
state.monitors = { laptop, virtual }
load_config(state)
H.exec = {}
H.binds["switch:on:Lid Switch"].fn()
check(last_rule_for("eDP-1").disabled == true, "lid closed with a virtual screen: laptop screen off, as before")
check(#lid_commands() == 0, "a virtual screen alone doesn't keep the computer awake")

-- a computer without a lid: the lid is never held
fake_files["/proc/acpi/button/lid/LID0/state"] = false
fake_files["lid"] = nil
state.monitors = { dell }
load_config(state)
fire("monitor.added", dell)
check(#lid_commands() == 0, "no lid: nothing held")
fake_files["/proc/acpi/button/lid/LID0/state"] = lid
fake_files["lid"] = lid
state = { monitors = { laptop, dell } }

-- Opening the lid counts as using the computer (Hyprland doesn't count it):
-- the screens come on, as for a key press, and the idle settings start over
local function dispatched(dsp, test)
    for _, d in ipairs(H.dispatched) do
        if d.dsp == dsp and test(d.args) then return true end
    end
    return false
end
local function picture_on(name)
    return dispatched("dpms", function(a) return type(a) == "table" and a.action == "enable" and a.monitor == name end)
end
write(lid, "state:      open\n")
local lcd = monitor("eDP-1", "Apple Computer Inc Color LCD")
local hdmi = monitor("HDMI-A-1", "Dell Inc. DELL U2419H 7XKJ123", true, { x = 1440, width = 1920, height = 1080 })
state = { monitors = { lcd, hdmi } }
load_config(state)
H.binds["switch:on:Lid Switch"].fn()
H.dispatched = {}
H.binds["switch:off:Lid Switch"].fn()
check(picture_on(nil), "lid opened: the screens come on")
check(dispatched("force_idle", function(a) return a == 0 end), "lid opened: counts as using the computer for the idle settings")
H.dispatched = {}
H.binds["switch:on:Lid Switch"].fn()
check(#H.dispatched == 0, "lid closed: nothing turned on")

-- A screen turned on again keeps the picture it had: the laptop screen, turned
-- off while the screens were dark, comes back black. Once Hyprland has turned
-- it on, its picture comes on too.
local function run_timers()
    local list = H.timers
    H.timers = {}
    for _, t in ipairs(list) do t.fn() end
end
write(lid, "state:      open\n")
load_config(state)
H.timers, H.dispatched = {}, {}
lcd.dpms_status, hdmi.dpms_status = false, true
fire("monitor.added", lcd)
check(#H.timers > 0 and #H.dispatched == 0, "laptop screen back with the lid open: its picture is looked at a moment later")
run_timers()
check(picture_on("eDP-1"), "laptop screen back black, the monitor's picture on: the laptop's comes on")
-- the other screens dark too: left for a key press to turn them all on
H.dispatched = {}
hdmi.dpms_status = false
fire("monitor.added", lcd)
run_timers()
check(#H.dispatched == 0, "every screen dark: the laptop screen stays dark with them")
-- no other screen (Hyprland's stand-in doesn't count)
H.dispatched = {}
state.monitors = { lcd, monitor("FALLBACK", "", true, { dpms_status = false }) }
fire("monitor.added", lcd)
run_timers()
check(picture_on("eDP-1"), "laptop screen back black, no monitor: its picture comes on")
-- already on: nothing to do
H.dispatched = {}
lcd.dpms_status = true
fire("monitor.added", lcd)
run_timers()
check(#H.dispatched == 0, "laptop screen back with its picture on: nothing to do")
-- the lid closed again before Hyprland got to it
H.dispatched = {}
lcd.dpms_status = false
fire("monitor.added", lcd)
H.binds["switch:on:Lid Switch"].fn()
run_timers()
check(not picture_on("eDP-1"), "lid closed again in the meantime: laptop screen left dark")
-- the laptop screen added with the lid closed
H.dispatched = {}
fire("monitor.added", lcd)
H.binds["switch:off:Lid Switch"].fn() -- (opened before Hyprland got to it)
H.dispatched = {}
run_timers()
check(not picture_on("eDP-1"), "laptop screen added with the lid closed: left as it is")
-- a monitor added: its picture is left as it is
state.monitors = { lcd, hdmi }
lcd.dpms_status, hdmi.dpms_status = true, false
H.dispatched = {}
fire("monitor.added", hdmi)
run_timers()
check(#H.dispatched == 0, "a monitor added: its picture is left as it is")
lcd.dpms_status, hdmi.dpms_status = nil, nil

-- saved settings: the Dell turned off, so closing the lid keeps the laptop on
write(lid, "state:      open\n")
write(env.XDG_CONFIG_HOME .. "/kirkshell/displays.json", [[{
  "outputs": {
    "Dell Inc. DELL U2419H 7XKJ123": { "name": "HDMI-A-1", "description": "Dell Inc. DELL U2419H 7XKJ123",
      "enabled": false, "mode": "1920x1080@60", "scale": 1.25, "transform": 0 }
  },
  "layouts": {}
}]])
load_config({ monitors = { laptop, dell } })
local startup = H.monitors[2]
check(startup and startup.output == "desc:Dell Inc. DELL U2419H 7XKJ123" and startup.disabled == true and startup.scale == 1.25,
    "saved screen settings are in place before the screens appear")
r = last_rule_for("HDMI-A-1")
check(r and r.disabled == true and r.mode == "1920x1080@60" and r.scale == 1.25, "a screen turned off in Kirkshell Settings stays off")
H.binds["switch:on:Lid Switch"].fn()
check(#rules_for("eDP-1") == 0, "lid closed, the other screen is off: laptop screen stays on")

-- saved layout for the two screens together
write(env.XDG_CONFIG_HOME .. "/kirkshell/displays.json", [[{
  "outputs": {
    "Dell Inc. DELL U2419H 7XKJ123": { "name": "HDMI-A-1", "description": "Dell Inc. DELL U2419H 7XKJ123", "enabled": true },
    "Apple Computer Inc Color LCD": { "name": "eDP-1", "description": "Apple Computer Inc Color LCD", "enabled": true, "scale": 1.5 }
  },
  "layouts": {
    "Apple Computer Inc Color LCD|Dell Inc. DELL U2419H 7XKJ123": {
      "Dell Inc. DELL U2419H 7XKJ123": { "x": 0, "y": 0 },
      "Apple Computer Inc Color LCD": { "x": 1920, "y": 300 }
    }
  }
}]])
load_config({ monitors = { laptop, dell } })
check(last_rule_for("HDMI-A-1").position == "0x0", "saved arrangement: Dell on the left")
check(last_rule_for("eDP-1").position == "1920x300" and last_rule_for("eDP-1").scale == 1.5, "saved arrangement and scale: laptop on the right")
-- with the lid closed the laptop screen is off and the Dell takes its own place
H.binds["switch:on:Lid Switch"].fn()
check(last_rule_for("eDP-1").disabled == true, "saved settings: lid still turns the laptop screen off")
check(last_rule_for("HDMI-A-1").position == "auto", "Dell alone: placed automatically")

-- never every screen off
write(env.XDG_CONFIG_HOME .. "/kirkshell/displays.json", [[{ "outputs": {
  "Dell Inc. DELL U2419H 7XKJ123": { "name": "HDMI-A-1", "enabled": false },
  "Apple Computer Inc Color LCD": { "name": "eDP-1", "enabled": false } } }]])
load_config({ monitors = { laptop, dell } })
check(last_rule_for("eDP-1").disabled == false and last_rule_for("HDMI-A-1").disabled == false, "never turns every screen off")

-- mirroring
write(env.XDG_CONFIG_HOME .. "/kirkshell/displays.json", [[{ "outputs": {
  "Dell Inc. DELL U2419H 7XKJ123": { "name": "HDMI-A-1", "enabled": true, "mirror": "Apple Computer Inc Color LCD" } } }]])
write(lid, "state:      open\n")
load_config({ monitors = { laptop, dell } })
check(last_rule_for("HDMI-A-1").mirror == "eDP-1", "a screen can show the same as another")

-- two screens of the same model without serial numbers
local a = monitor("DP-1", "Acme Display", true)
local b = monitor("DP-2", "Acme Display", true)
local keys = kirkshell.screen_keys({ a, b })
check(keys["DP-1"] == "Acme Display (DP-1)" and keys["DP-2"] == "Acme Display (DP-2)", "same-model screens told apart")
check(kirkshell.layout_key({ "b", "a" }) == "a|b", "layout key sorted")
-- byte order, the same as Kirkshell Settings uses (capitals before small letters)
check(kirkshell.layout_key({ "apple LCD", "Dell U2419H", "Dell" }) == "Dell|Dell U2419H|apple LCD", "layout key sorted byte by byte")
os.remove(env.XDG_CONFIG_HOME .. "/kirkshell/displays.json")

-- 6. Quick tiling ---------------------------------------------------------------
local win = { address = "0xabc", floating = true, fullscreen = 0, at = { x = 100, y = 120 }, size = { x = 800, y = 600 },
              monitor = monitor("eDP-1", "Apple Computer Inc Color LCD") }
load_config({ hyprbars = true, monitors = { win.monitor }, active_window = win })
local function last_geometry()
    local size, pos
    for _, d in ipairs(H.dispatched) do
        if d.dsp == "window.resize" then size = d.args end
        if d.dsp == "window.move" and d.args.x then pos = d.args end
    end
    return pos, size
end
H.binds["SUPER + Left"].fn()
local pos, size = last_geometry()
-- work area 1440 x 856 (panel 44 at the bottom), less the gap of 8 round it:
-- 1424 x 840 at 8, 8; frame: 35 on top, 1 at the sides
check(pos and pos.x == 9 and pos.y == 43 and size.x == 706 and size.y == 804, "Meta+Left: left half, with the gap")
win.at, win.size = { x = pos.x, y = pos.y }, { x = size.x, y = size.y }
H.binds["SUPER + Up"].fn()
pos, size = last_geometry()
check(pos and pos.x == 9 and pos.y == 43 and size.x == 706 and size.y == 380, "then Meta+Up: top left quarter")
win.at, win.size = { x = pos.x, y = pos.y }, { x = size.x, y = size.y }
H.binds["SUPER + Down"].fn()
pos, size = last_geometry()
check(pos and size.y == 804, "then Meta+Down: back to the left half")
win.at, win.size = { x = pos.x, y = pos.y }, { x = size.x, y = size.y }
H.binds["SUPER + Right"].fn()
pos, size = last_geometry()
check(pos and pos.x == 100 and pos.y == 120 and size.x == 800 and size.y == 600, "then Meta+Right: back where it was")
-- edge to edge without the gap
write(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json", '{ "floatingMaximized": false }')
win.at, win.size = { x = 100, y = 120 }, { x = 800, y = 600 }
load_config({ hyprbars = true, monitors = { win.monitor }, active_window = win })
H.binds["SUPER + Right"].fn()
pos, size = last_geometry()
check(pos and pos.x == 721 and pos.y == 35 and size.x == 718 and size.y == 820, "no gap: Meta+Right fills the right half")
os.remove(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json")
-- a window without a title bar (Firefox draws its own) goes right up to the top of the tile
local fox = { address = "0xf0", floating = true, class = "firefox", fullscreen = 0, at = { x = 100, y = 120 },
              size = { x = 800, y = 600 }, monitor = win.monitor, tags = { "kirkshell-no-title-bar" } }
load_config({ hyprbars = true, kirkshell = { title_bars = function() end }, monitors = { win.monitor }, active_window = fox })
H.binds["SUPER + Left"].fn()
pos, size = last_geometry()
check(pos and pos.x == 9 and pos.y == 9 and size.x == 706 and size.y == 838, "Meta+Left on a window without a title bar")
load_config({ hyprbars = true, monitors = { win.monitor }, active_window = win })
-- a tiled window is moved in the layout instead
win.floating = false
H.dispatched = {}
H.binds["SUPER + Left"].fn()
check(H.dispatched[1] and H.dispatched[1].dsp == "window.move" and H.dispatched[1].args.direction == "left", "tiled window: moved left in the layout")

-- 7. Maximize -------------------------------------------------------------------
-- Kirkshell maximizes floating windows itself (by size and place, with tags),
-- so they stay ordinary windows that others can go above.
do
    local function box(w) return string.format("%d,%d %dx%d", w.at.x, w.at.y, w.size.x, w.size.y) end
    local function tagged(w, t)
        for _, x in ipairs(w.tags or {}) do if x == t then return true end end
        return false
    end
    -- no tags but the one saying it has no title bar (Firefox draws its own)
    local function untagged(w)
        for _, x in ipairs(w.tags or {}) do
            if x ~= "kirkshell-no-title-bar" then return false end
        end
        return true
    end
    local function record(w)
        for _, x in ipairs(w.tags or {}) do
            if x:match("^kirkshell%-maximized:") then return x end
        end
        return nil
    end
    local function events(prefix)
        local list = {}
        for _, d in ipairs(H.dispatched) do
            if d.dsp == "event" and tostring(d.args):sub(1, #prefix) == prefix then table.insert(list, d.args) end
        end
        return list
    end
    local function dispatched(dsp)
        for _, d in ipairs(H.dispatched) do
            if d.dsp == dsp then return d end
        end
    end
    -- run what Kirkshell left for later (timers), as Hyprland would
    local function run_timers()
        for _ = 1, 10 do
            local list = H.timers
            H.timers = {}
            if #list == 0 then return end
            for _, t in ipairs(list) do
                if t.enabled then t.fn() end
            end
        end
    end
    local function window(address, class, extra)
        local w = { address = address, class = class, title = class, floating = true, fullscreen = 0, xwayland = false,
                    at = { x = 100, y = 120 }, size = { x = 800, y = 600 }, tags = {},
                    workspace = { id = 1, name = "1", special = false } }
        for k, v in pairs(extra or {}) do w[k] = v end
        return w
    end

    local mon = monitor("eDP-1", "Apple Computer Inc Color LCD")
    local told = {}
    local limits = {}
    local taken = {}
    local unmanaged = {} -- X11 menus, tooltips and overlays
    -- apps that leave room round their window for a shadow, so they always
    -- hear that it is maximized (the plugin sees to that)
    local roomy = { ["0xf1"] = true }
    local plugin = {
        set_maximized = function(address, on) told[address] = on end,
        size_limits = function(address)
            local l = limits[address] or { 0, 0, 0, 0 }
            return l[1], l[2], l[3], l[4]
        end,
        take_maximize_requests = function(address) taken[address] = true end,
        managed = function(address) return not unmanaged[address] end,
        leaves_room = function(address) return roomy[address] == true end,
        title_bars = function() end,
    }
    local kate = window("0xa1", "org.kde.kate", { monitor = mon })
    -- (the plugin finds Firefox draws its own title bar)
    local fox = window("0xf1", "firefox", { monitor = mon, tags = { "kirkshell-no-title-bar" } })
    local old = window("0xb1", "xterm", { monitor = mon, xwayland = true })
    local state = { live = true, hyprbars = true, kirkshell = plugin, monitors = { mon },
                    windows = { kate, fox, old }, active_window = kate }
    load_config(state)
    check(rule_named("kirkshell-maximize-requests") ~= nil
          and rule_named("kirkshell-maximize-requests").suppress_event == "maximize",
          "with the plugin, Hyprland leaves apps' maximize requests to Kirkshell")
    check(taken["0xa1"] and taken["0xf1"] and taken["0xb1"],
          "also those of the windows already open (after an update), which the rule doesn't reach")
    check(#kate.tags == 0 and untagged(fox) and #old.tags == 0 and next(told) == nil,
          "the windows open stay as they are")

    -- the maximize button on the title bar (it acts on the active window)
    kirkshell.toggle_maximize()
    -- work area 1440 x 856, less the gap of 8 round it: 1424 x 840 at 8, 8;
    -- frame: 35 on top (title bar), 1 at the sides
    check(kate.fullscreen == 0 and not dispatched("window.fullscreen"),
          "maximize: not Hyprland's maximize, so other windows can still come in front")
    check(box(kate) == "9,43 1422x804", "maximize: all of the screen but the panel, the gap and the title bar (" .. box(kate) .. ")")
    check(tagged(kate, "kirkshell-maximized") and record(kate) == "kirkshell-maximized:100,120,800,600,9,43,1422,804",
          "maximize: tagged, with where it was")
    check(kirkshell.is_maximized(kate), "maximize: the window counts as maximized")
    check(events("kirkshell-maximized,0xa1,1")[1] ~= nil, "maximize: the panel is told (for its menu)")
    check(told["0xa1"] == true, "the app is told so")
    local f = kirkshell.frame_of(kate)
    check(f.top == 35 and f.side == 1 and f.radius == 12, "a maximized window keeps its frame and round corners")
    H.dispatched = {}
    kirkshell.toggle_maximize("0xa1")
    check(box(kate) == "100,120 800x600" and #kate.tags == 0, "maximize again: back where it was (" .. box(kate) .. ")")
    check(events("kirkshell-maximized,0xa1,0")[1] ~= nil, "restore: the panel is told")
    check(told["0xa1"] == false, "restore: and so is the app")
    check(not kirkshell.is_maximized(kate), "restore: not maximized")

    -- Meta+F (and Meta+PageUp) do the same as the button
    for _, key in ipairs({ "SUPER + F", "SUPER + Page_Up" }) do
        H.binds[key].fn()
        check(box(kate) == "9,43 1422x804" and tagged(kate, "kirkshell-maximized") and kate.fullscreen == 0,
              key .. " maximizes as the button does (" .. box(kate) .. ")")
        H.binds[key].fn()
        check(box(kate) == "100,120 800x600" and #kate.tags == 0, key .. " again: back where it was (" .. box(kate) .. ")")
    end

    -- Firefox's own maximize button (it has no Kirkshell title bar): its
    -- request comes from the plugin, as a click (no state, from Wayland)
    kirkshell.app_maximize("0xf1", nil, false)
    check(box(fox) == "9,9 1422x838", "an app's own maximize button maximizes it (no title bar: up to the gap) (" .. box(fox) .. ")")
    kirkshell.app_maximize("0xf1", nil, false)
    check(box(fox) == "100,120 800x600" and untagged(fox), "and again restores it")
    -- such an app asking to be maximized (its button asks to restore, as it
    -- always hears it is maximized): maximized, and it stays so if it asks
    -- again
    kirkshell.app_maximize("0xf1", true, false)
    check(box(fox) == "9,9 1422x838" and tagged(fox, "kirkshell-maximized"), "an app asking to be maximized is maximized")
    kirkshell.app_maximize("0xf1", true, false)
    check(box(fox) == "9,9 1422x838" and tagged(fox, "kirkshell-maximized"), "asking again: stays maximized")
    kirkshell.app_maximize("0xf1", nil, false)
    check(box(fox) == "100,120 800x600" and untagged(fox), "and a click on its button restores it")

    -- an app that hears whether it is maximized says what it wants
    kirkshell.app_maximize("0xa1", true, false)
    check(box(kate) == "9,43 1422x804" and told["0xa1"] == true, "a Wayland app asking to be maximized is maximized")
    kirkshell.app_maximize("0xa1", false, false)
    check(box(kate) == "100,120 800x600" and #kate.tags == 0 and told["0xa1"] == false, "and asking to restore restores it")

    -- an app that doesn't take exactly the size it is given (Chrome) still
    -- counts as maximized, so its button restores it
    kirkshell.app_maximize("0xf1", nil, false)
    fox.size = { x = 1416, y = 832 }
    kirkshell.refit_maximized()
    check(tagged(fox, "kirkshell-maximized"), "a few pixels off the maximized size: still maximized")
    kirkshell.app_maximize("0xf1", nil, false)
    check(box(fox) == "100,120 800x600" and untagged(fox), "a few pixels off: its button restores it (" .. box(fox) .. ")")
    -- moved or resized by more than that: an ordinary window again
    kirkshell.app_maximize("0xf1", nil, false)
    fox.size = { x = 1200, y = 700 }
    kirkshell.refit_maximized()
    check(untagged(fox), "made much smaller by the app: not maximized any more")

    -- an app that opens as big as the screen without being maximized (Chrome
    -- remembering it was maximized): its button makes it smaller, to the
    -- middle of the screen
    fox.at, fox.size = { x = 9, y = 9 }, { x = 1422, y = 838 }
    kirkshell.app_maximize("0xf1", nil, false)
    check(box(fox) == "240,142 960x570" and untagged(fox), "full size, not maximized: its button makes it smaller (" .. box(fox) .. ")")
    kirkshell.app_maximize("0xf1", nil, false)
    check(tagged(fox, "kirkshell-maximized") and box(fox) == "9,9 1422x838", "and maximizes it again")
    kirkshell.app_maximize("0xf1", nil, false)
    check(box(fox) == "240,142 960x570", "and back to the smaller size")
    -- the title bar button on a full-size window does the same
    kate.at, kate.size = { x = 9, y = 43 }, { x = 1422, y = 804 }
    kirkshell.toggle_maximize("0xa1")
    check(#kate.tags == 0 and box(kate) ~= "9,43 1422x804", "title bar button on a full-size window: made smaller (" .. box(kate) .. ")")
    -- maximized from full size: it comes back smaller, not full size again
    fox.at, fox.size = { x = 20, y = 20 }, { x = 1410, y = 820 }
    kirkshell.toggle_maximize("0xf1")
    check(box(fox) == "240,142 960x570" and untagged(fox), "nearly full size: the button makes it smaller (" .. box(fox) .. ")")
    fox.tags = { "kirkshell-no-title-bar", "kirkshell-maximized", "kirkshell-maximized:9,9,1422,838,9,9,1422,838" }
    fox.at, fox.size = { x = 9, y = 9 }, { x = 1422, y = 838 }
    kirkshell.app_maximize("0xf1", nil, false)
    check(box(fox) == "240,142 960x570" and untagged(fox), "maximized from full size before: restored smaller (" .. box(fox) .. ")")
    fox.at, fox.size = { x = 100, y = 120 }, { x = 800, y = 600 }
    kate.at, kate.size = { x = 100, y = 120 }, { x = 800, y = 600 }

    -- an X11 app says what it wants, and is told
    kirkshell.app_maximize("0xb1", true, false)
    check(tagged(old, "kirkshell-maximized") and told["0xb1"] == true, "X11 app: maximized, and told so")
    local before = box(old)
    kirkshell.app_maximize("0xb1", true, false)
    check(box(old) == before and tagged(old, "kirkshell-maximized"), "X11 app asking again: stays maximized")
    kirkshell.app_maximize("0xb1", false, false)
    check(box(old) == "100,120 800x600" and told["0xb1"] == false, "X11 app asking to restore: restored, and told so")
    -- an X11 app as big as the screen that wasn't told it is maximized shows
    -- its maximize button: a click on it maximizes it properly, so it shows
    -- its restore button, which makes it smaller
    old.at, old.size = { x = 9, y = 43 }, { x = 1422, y = 804 }
    told["0xb1"] = nil
    kirkshell.app_maximize("0xb1", true, false)
    check(tagged(old, "kirkshell-maximized") and told["0xb1"] == true and box(old) == "9,43 1422x804",
          "X11 app as big as the screen asking to be maximized: maximized, and told so (" .. box(old) .. ")")
    check(record(old) == "kirkshell-maximized:240,142,960,570,9,43,1422,804",
          "it comes back smaller, in the middle of the screen (" .. tostring(record(old)) .. ")")
    kirkshell.app_maximize("0xb1", false, false)
    check(box(old) == "240,142 960x570" and #old.tags == 0 and told["0xb1"] == false,
          "so its restore button makes it smaller (" .. box(old) .. ")")
    old.at, old.size = { x = 100, y = 120 }, { x = 800, y = 600 }

    -- leaving full screen, some apps ask to be maximized again: not a click
    fox.fullscreen = 2
    fire("window.fullscreen", fox)
    fox.fullscreen = 0
    fire("window.fullscreen", fox)
    kirkshell.app_maximize("0xf1", nil, false)
    check(untagged(fox) and box(fox) == "100,120 800x600", "an app's request right after leaving full screen is ignored")
    kirkshell.app_maximize("0xf1", nil, false)
    check(tagged(fox, "kirkshell-maximized"), "the next click on its button works")
    kirkshell.toggle_maximize("0xf1")
    fox.fullscreen = 2
    fire("window.fullscreen", fox)
    fox.fullscreen = 0
    fire("window.fullscreen", fox)
    run_timers()
    kirkshell.app_maximize("0xf1", nil, false)
    check(tagged(fox, "kirkshell-maximized"), "a moment after leaving full screen, its button works again")
    kirkshell.toggle_maximize("0xf1")

    -- the panel's menu on a full screen window: out of full screen, then maximized
    fox.fullscreen, fox.floating_size = 2, { x = 800, y = 600 }
    kirkshell.toggle_maximize("0xf1")
    check(fox.fullscreen == 0 and box(fox) == "9,9 1422x838", "Maximize on a full screen window (" .. box(fox) .. ")")
    kirkshell.toggle_maximize("0xf1")
    check(box(fox) == "320,128 800x600", "and restore: its size from before full screen (" .. box(fox) .. ")")
    fox.at = { x = 100, y = 120 }

    -- a maximized window coming back from full screen (Hyprland puts it in
    -- the middle of the screen) is maximized where it was
    kirkshell.toggle_maximize("0xa1")
    hl.dispatch(hl.dsp.window.fullscreen({ window = kate, mode = "fullscreen", action = "set" }))
    hl.dispatch(hl.dsp.window.fullscreen({ window = kate, mode = "fullscreen", action = "unset" }))
    run_timers()
    check(box(kate) == "9,43 1422x804" and tagged(kate, "kirkshell-maximized"),
          "back from full screen: maximized where it was (" .. box(kate) .. ")")
    kirkshell.toggle_maximize("0xa1")
    check(box(kate) == "100,120 800x600", "and restores as before (" .. box(kate) .. ")")
    -- the same for one moved a little some other way
    kirkshell.toggle_maximize("0xa1")
    kate.at = { x = 12, y = 41 }
    fire("monitor.layout_changed")
    run_timers()
    check(box(kate) == "9,43 1422x804" and tagged(kate, "kirkshell-maximized"),
          "a maximized window moved a little is put back (" .. box(kate) .. ")")
    kirkshell.toggle_maximize("0xa1")
    kate.floating_size = nil

    -- an X11 app asking to be maximized as it opens
    kirkshell.app_maximize("0xb1", true, true)
    check(tagged(old, "kirkshell-maximized"), "an app opening maximized is maximized")
    kirkshell.toggle_maximize("0xb1")
    -- a Wayland app too, and it goes back to the size it opened with
    kirkshell.app_maximize("0xa1", true, true)
    check(box(kate) == "9,43 1422x804" and record(kate) == "kirkshell-maximized:100,120,800,600,9,43,1422,804",
          "a Wayland app opening maximized is maximized (" .. tostring(record(kate)) .. ")")
    kirkshell.toggle_maximize("0xa1")
    check(box(kate) == "100,120 800x600", "and goes back to the size it opened with")
    -- unless that is tiny (Konsole, if it has only been maximized so far)
    kate.at, kate.size = { x = 606, y = 378 }, { x = 228, y = 100 }
    kirkshell.app_maximize("0xa1", true, true)
    kirkshell.toggle_maximize("0xa1")
    check(box(kate) == "240,142 960x570", "or to the middle of the screen, if that is tiny (" .. box(kate) .. ")")
    kate.at, kate.size = { x = 100, y = 120 }, { x = 800, y = 600 }

    -- a window the app won't let be bigger than 500 x 400: as big as it may,
    -- in the middle
    limits["0xa1"] = { 200, 150, 500, 400 }
    kate.size = { x = 400, y = 300 }
    kirkshell.toggle_maximize("0xa1")
    check(box(kate) == "470,245 500x400", "a window with a biggest size: that size, in the middle (" .. box(kate) .. ")")
    kirkshell.toggle_maximize("0xa1")
    check(box(kate) == "100,120 400x300", "and back")
    limits["0xa1"] = { 400, 300, 400, 300 }
    H.dispatched = {}
    kirkshell.toggle_maximize("0xa1")
    check(#kate.tags == 0 and box(kate) == "100,120 400x300" and not dispatched("window.resize"),
          "a window that can't get bigger stays as it is")
    limits["0xa1"] = nil
    kate.size = { x = 800, y = 600 }

    -- the panel changes size: maximized windows follow it
    kirkshell.toggle_maximize("0xa1")
    mon.reserved = { top = 0, right = 0, bottom = 60, left = 0 }
    fire("layer.opened", {})
    run_timers()
    check(box(kate) == "9,43 1422x788", "the panel grows: a maximized window gets smaller with it (" .. box(kate) .. ")")
    check(record(kate) == "kirkshell-maximized:100,120,800,600,9,43,1422,788", "and remembers its new box")
    -- moved to another screen (Hyprland keeps its place on the screen)
    local dell = monitor("DP-1", "Dell Inc. DELL U2720Q", true, { x = 1440, width = 2560, height = 1440 })
    state.monitors = { mon, dell }
    kate.monitor, kate.at = dell, { x = 1440 + 9, y = 43 }
    fire("window.move_to_workspace", kate, { id = 2 })
    run_timers()
    check(box(kate) == "1449,43 2542x1344", "on a bigger screen it fills that screen (" .. box(kate) .. ")")
    kirkshell.toggle_maximize("0xa1")
    check(box(kate) == "1540,120 800x600", "and restores to its place on that screen (" .. box(kate) .. ")")
    kate.monitor, kate.at = mon, { x = 100, y = 120 }
    state.monitors = { mon }
    mon.reserved = { top = 0, right = 0, bottom = 44, left = 0 }

    -- moved by hand while maximized (without the plugin to catch the drag):
    -- an ordinary window again
    kirkshell.toggle_maximize("0xa1")
    kate.at = { x = 300, y = 200 }
    fire("monitor.layout_changed")
    run_timers()
    check(#kate.tags == 0 and box(kate) == "300,200 1422x804", "a maximized window dragged away is not maximized any more")
    kate.at, kate.size = { x = 100, y = 120 }, { x = 800, y = 600 }

    -- quick tiling a maximized window: tiled, and back to where it was before
    kirkshell.toggle_maximize("0xa1")
    H.binds["SUPER + Left"].fn()
    check(box(kate) == "9,43 706x804" and #kate.tags == 0, "Meta+Left on a maximized window: the left half (" .. box(kate) .. ")")
    H.binds["SUPER + Right"].fn()
    check(box(kate) == "100,120 800x600", "Meta+Right then: back to where it was before it was maximized (" .. box(kate) .. ")")
    -- maximizing a quick-tiled window, and back to the tile
    H.binds["SUPER + Left"].fn()
    kirkshell.toggle_maximize("0xa1")
    check(box(kate) == "9,43 1422x804", "a tiled window maximizes")
    kirkshell.toggle_maximize("0xa1")
    check(box(kate) == "9,43 706x804", "and goes back to its tile")
    H.binds["SUPER + Right"].fn()
    check(box(kate) == "100,120 800x600", "from where Meta+Right still goes back")

    -- tiled with Meta+T while maximized: not maximized any more
    kirkshell.toggle_maximize("0xa1")
    kate.floating = false
    fire("window.update_state", kate, { float = false })
    check(#kate.tags == 0, "a maximized window that gets tiled loses the tags")
    H.dispatched = {}
    kirkshell.toggle_maximize("0xa1")
    local d = dispatched("window.fullscreen")
    check(d and d.args.mode == "maximized" and d.args.action == "toggle", "a tiled window uses Hyprland's maximize")
    kate.floating, kate.fullscreen = true, 0
    kate.at, kate.size, kate.saved = { x = 100, y = 120 }, { x = 800, y = 600 }, nil

    -- maximized by Hyprland (from before, or a key of your own): made
    -- Kirkshell's maximize, and restores to its size from before (in the
    -- middle of the screen, where Hyprland puts it)
    kate.floating_size = { x = 800, y = 600 }
    kate.fullscreen, kate.at, kate.size = 1, { x = 0, y = 0 }, { x = 1440, y = 856 }
    fire("config.reloaded")
    run_timers()
    check(kate.fullscreen == 0 and box(kate) == "9,43 1422x804" and tagged(kate, "kirkshell-maximized"),
          "a window Hyprland maximized becomes Kirkshell's maximize (" .. box(kate) .. ")")
    kirkshell.toggle_maximize("0xa1")
    check(box(kate) == "320,128 800x600", "and restores to its size from before (" .. box(kate) .. ")")
    -- one that was as big as the screen (not a click: it stays maximized)
    kate.floating_size = { x = 1422, y = 804 }
    kate.fullscreen, kate.at, kate.size = 1, { x = 0, y = 0 }, { x = 1440, y = 856 }
    fire("config.reloaded")
    run_timers()
    check(kate.fullscreen == 0 and box(kate) == "9,43 1422x804" and tagged(kate, "kirkshell-maximized"),
          "one Hyprland maximized from as big as the screen stays maximized (" .. box(kate) .. ")")
    kirkshell.toggle_maximize("0xa1")
    check(box(kate) == "240,142 960x570", "and restores smaller (" .. box(kate) .. ")")
    kate.at, kate.size, kate.floating_size = { x = 100, y = 120 }, { x = 800, y = 600 }, nil

    -- a window that opens as big as the screen opens maximized (Chrome
    -- remembering its size): its own button then makes it smaller
    local chrome = window("0xc1", "google-chrome", { monitor = mon, at = { x = 9, y = 9 }, size = { x = 1422, y = 838 },
                                                     tags = { "kirkshell-no-title-bar" } })
    table.insert(state.windows, chrome)
    H.dispatched = {}
    fire("window.open", chrome)
    check(tagged(chrome, "kirkshell-maximized") and box(chrome) == "9,9 1422x838",
          "a window opening as big as the screen is maximized (" .. box(chrome) .. ")")
    check(events("kirkshell-maximized,0xc1,1")[1] ~= nil, "and the panel's menu says so")
    kirkshell.app_maximize("0xc1", nil, false)
    check(box(chrome) == "240,142 960x570" and untagged(chrome), "its own button makes it smaller (" .. box(chrome) .. ")")
    -- an X11 app too, and it is told, so it shows its restore button
    local electron = window("0xc2", "electron-app", { monitor = mon, xwayland = true, at = { x = 9, y = 43 },
                                                      size = { x = 1422, y = 804 } })
    table.insert(state.windows, electron)
    fire("window.open", electron)
    check(tagged(electron, "kirkshell-maximized") and told["0xc2"] == true,
          "an X11 app opening as big as the screen: maximized, and told so")
    kirkshell.app_maximize("0xc2", false, false)
    check(box(electron) == "240,142 960x570" and told["0xc2"] == false,
          "and its restore button makes it smaller (" .. box(electron) .. ")")
    -- but not X11 menus or overlays, games as big as the whole screen,
    -- smaller windows, tiled ones or minimized ones
    local overlay = window("0xc3", "electron-app", { monitor = mon, xwayland = true, at = { x = 0, y = 0 },
                                                     size = { x = 1440, y = 856 } })
    unmanaged["0xc3"] = true
    local game = window("0xc4", "steam_app_42", { monitor = mon, xwayland = true, at = { x = 0, y = 0 },
                                                  size = { x = 1440, y = 900 } })
    local small = window("0xc5", "org.kde.kate", { monitor = mon })
    local tiled = window("0xc6", "org.kde.kate", { monitor = mon, floating = false, at = { x = 9, y = 43 },
                                                   size = { x = 1422, y = 804 } })
    local hidden = window("0xc7", "org.kde.kate", { monitor = mon, at = { x = 9, y = 43 }, size = { x = 1422, y = 804 },
                                                    workspace = { id = -98, name = "special:minimized", special = true } })
    for _, w in ipairs({ overlay, game, small, tiled, hidden }) do
        fire("window.open", w)
        check(#w.tags == 0 and told[w.address] == nil, "left as it is as it opens: " .. w.address .. " " .. box(w))
    end
    check(box(game) == "0,0 1440x900", "a game as big as the whole screen stays so")
    -- one too big for the screen is made to fit, with its title bar in view
    -- (Hyprland puts the top of Chrome's first window above the screen)
    local first = window("0xe8", "google-chrome", { monitor = mon, at = { x = 205, y = -24 }, size = { x = 1030, y = 880 },
                                                    tags = { "kirkshell-no-title-bar" } })
    table.insert(state.windows, first)
    fire("window.open", first)
    check(box(first) == "205,9 1030x838" and untagged(first), "too tall for the screen: made to fit (" .. box(first) .. ")")
    local wide = window("0xe9", "org.kde.kate", { monitor = mon, at = { x = -130, y = 200 }, size = { x = 1700, y = 400 } })
    table.insert(state.windows, wide)
    fire("window.open", wide)
    check(box(wide) == "9,200 1422x400" and #wide.tags == 0, "too wide: made to fit (" .. box(wide) .. ")")
    limits["0xea"] = { 700, 950, 0, 0 }
    local stubborn = window("0xea", "org.kde.kate", { monitor = mon, at = { x = 370, y = -95 }, size = { x = 700, y = 950 } })
    table.insert(state.windows, stubborn)
    fire("window.open", stubborn)
    check(box(stubborn) == "370,43 700x950", "one that can't get smaller: its title bar in view (" .. box(stubborn) .. ")")
    limits["0xea"] = nil
    local snug = window("0xeb", "org.kde.kate", { monitor = mon, at = { x = 300, y = 36 }, size = { x = 700, y = 818 } })
    fire("window.open", snug)
    check(box(snug) == "300,36 700x818", "one that just fits is left where it is (" .. box(snug) .. ")")
    -- one that fits, but in the middle its title bar is above the screen
    -- (Hyprland doesn't count it); apps' own title bars are part of the window
    local settings = window("0xec", "org.quickshell", { monitor = mon, at = { x = 220, y = 30 }, size = { x = 1000, y = 780 } })
    table.insert(state.windows, settings)
    fire("window.open", settings)
    check(box(settings) == "220,43 1000x780", "one with its title bar above the screen: moved down (" .. box(settings) .. ")")
    local own = window("0xed", "conky", { monitor = mon, at = { x = 0, y = 0 }, size = { x = 300, y = 700 },
                                          tags = { "kirkshell-no-title-bar" } })
    table.insert(state.windows, own)
    fire("window.open", own)
    check(box(own) == "0,0 300x700", "one without Kirkshell's title bar stays at the top (" .. box(own) .. ")")

    -- after an update the plugin is loaded with windows open: those as big
    -- as the screen are maximized, X11 apps maximized before are told
    local big = window("0xd1", "google-chrome", { monitor = mon, at = { x = 9, y = 9 }, size = { x = 1422, y = 838 },
                                                  tags = { "kirkshell-no-title-bar" } })
    local was_max = window("0xd2", "electron-app", { monitor = mon, xwayland = true, at = { x = 9, y = 43 },
                                                     size = { x = 1422, y = 804 },
                                                     tags = { "kirkshell-maximized", "kirkshell-maximized:100,120,800,600,9,43,1422,804" } })
    local windows_before = state.windows

    -- Apps that always hear they are maximized (Chrome, Firefox) can't tell
    -- how big their window is: Kirkshell keeps it. (They ask to be maximized
    -- as they open, if they were open before.)
    local kept_file = env.XDG_STATE_HOME .. "/kirkshell/window-sizes.json"
    write(kept_file, "not what it should be")
    load_config(state)
    local json = require("kirkshell.json")
    local function kept(class)
        local t = json.read(kept_file)
        local c = type(t) == "table" and t[class]
        return c and string.format("%dx%d%s%s", c.w, c.h, c.maximized and " maximized" or "", c.reopened and "" or " (first)") or "nothing"
    end
    local next_address = 0x1000
    -- opens a window, as Hyprland would (in the middle); "asks": it was open before
    local function open(class, w, h, asks, extra)
        next_address = next_address + 1
        local address = string.format("0x%x", next_address)
        local win = window(address, class, { monitor = mon, at = { x = (1440 - w) // 2, y = (900 - h) // 2 }, size = { x = w, y = h },
                                             tags = { "kirkshell-no-title-bar" }, focus_history_id = 0 })
        for k, v in pairs(extra or {}) do win[k] = v end
        roomy[address] = not win.xwayland and class ~= "org.kde.konsole"
        for _, other in ipairs(state.windows) do
            if other.focus_history_id then other.focus_history_id = other.focus_history_id + 1 end
        end
        table.insert(state.windows, win)
        fire("window.open", win)
        if asks then kirkshell.app_maximize(address, nil, true) end
        return win
    end
    local function close(win)
        fire("window.close", win)
        for i, w in ipairs(state.windows) do
            if w == win then table.remove(state.windows, i) break end
        end
    end
    state.windows = {}

    -- its first time: the size it closes with is kept
    local web = open("firefox", 1000, 700, false)
    check(box(web) == "220,100 1000x700" and untagged(web), "sizes: the first time, the app's own")
    web.at, web.size = { x = 40, y = 60 }, { x = 1200, y = 640 }
    local pip = open("firefox", 432, 243, false, { pinned = true })
    close(web)
    check(kept("firefox") == "1200x640 (first)", "sizes: kept as it closes (" .. kept("firefox") .. ")")
    -- the next time it asks, and gets it, round the same middle (Firefox
    -- opens small then)
    web = open("firefox", 590, 380, true)
    check(box(web) == "120,130 1200x640" and not tagged(web, "kirkshell-maximized"), "sizes: as big the next time (" .. box(web) .. ")")
    check(tagged(web, "kirkshell-reopened"), "sizes: and known as a window of an app that was open before")
    close(pip)
    check(kept("firefox") == "1200x640 (first)", "sizes: picture in picture doesn't count (" .. kept("firefox") .. ")")
    -- a smaller extra window doesn't ask, and isn't what is kept
    local extra = open("firefox", 500, 300, false)
    check(box(extra) == "470,300 500x300" and untagged(extra), "sizes: an extra window stays as it is")
    -- another window of the app: as big as the one used last
    web.size = { x = 1100, y = 600 }
    local second = open("firefox", 590, 380, true)
    check(box(second) == "170,150 1100x600", "sizes: another window is as big as the one open (" .. box(second) .. ")")
    second.size = { x = 900, y = 500 }
    close(second)
    check(kept("firefox") == "900x500", "sizes: kept from the window closed last (" .. kept("firefox") .. ")")
    close(web)
    check(kept("firefox") == "1100x600", "sizes: and the next (" .. kept("firefox") .. ")")
    close(extra)
    check(kept("firefox") == "1100x600", "sizes: not from an extra window (" .. kept("firefox") .. ")")
    -- after a reload of the settings (the tags are still there)
    web = open("firefox", 590, 380, true)
    load_config(state)
    web.size = { x = 1000, y = 610 }
    close(web)
    check(kept("firefox") == "1000x610", "sizes: also after a reload (" .. kept("firefox") .. ")")

    -- closed while maximized: opens maximized, and restores to its size
    web = open("firefox", 590, 380, true)
    kirkshell.app_maximize(web.address, nil, false)
    check(tagged(web, "kirkshell-maximized"), "sizes: maximized")
    close(web)
    check(kept("firefox") == "1000x610 maximized", "sizes: that it was maximized is kept, with its own size (" .. kept("firefox") .. ")")
    web = open("firefox", 590, 380, true)
    check(tagged(web, "kirkshell-maximized") and box(web) == "9,9 1422x838", "sizes: closed maximized, opens maximized (" .. box(web) .. ")")
    second = open("firefox", 590, 380, true)
    check(tagged(second, "kirkshell-maximized"), "sizes: a new window next to a maximized one too")
    close(second)
    kirkshell.app_maximize(web.address, nil, false)
    check(box(web) == "220,145 1000x610" and not tagged(web, "kirkshell-maximized"), "sizes: and restores to its own size (" .. box(web) .. ")")
    -- full screen as it closes: the size from before stays
    web.fullscreen, web.at, web.size = 2, { x = 0, y = 0 }, { x = 1440, y = 900 }
    close(web)
    check(kept("firefox") == "1000x610 maximized", "sizes: nothing kept of full screen (" .. kept("firefox") .. ")")
    -- still open as Hyprland ends
    web = open("firefox", 590, 380, true)
    kirkshell.app_maximize(web.address, nil, false)
    web.size = { x = 1010, y = 620 }
    fire("hyprland.shutdown")
    check(kept("firefox") == "1010x620", "sizes: kept as Hyprland ends (" .. kept("firefox") .. ")")
    close(web)

    -- from a bigger screen: made to fit this one
    write(kept_file, '{"google-chrome":{"w":2000,"h":1300,"maximized":false,"reopened":true}, "chromium":{"w":0,"h":"x"}, "firefox":7}')
    load_config(state)
    web = open("google-chrome", 1030, 838, true)
    check(tagged(web, "kirkshell-maximized") and box(web) == "9,9 1422x838", "sizes: bigger than this screen: maximized on it (" .. box(web) .. ")")
    state.windows = {}
    -- it opened as big as the screen, but was smaller before
    write(kept_file, '{"google-chrome":{"w":1000,"h":700,"maximized":false,"reopened":true}}')
    load_config(state)
    web = open("google-chrome", 1430, 840, true)
    check(not tagged(web, "kirkshell-maximized") and box(web) == "220,78 1000x700", "sizes: opening as big as the screen, but smaller before (" .. box(web) .. ")")
    state.windows = {}
    -- not known: a small one gets two thirds of the screen, others stay
    web = open("chromium", 1030, 838, true)
    check(box(web) == "205,31 1030x838" and not tagged(web, "kirkshell-maximized"), "sizes: not known, the app's own (" .. box(web) .. ")")
    state.windows = {}
    web = open("firefox", 590, 380, true)
    check(box(web) == "240,164 960x570", "sizes: not known and small, two thirds of the screen (" .. box(web) .. ")")
    state.windows = {}
    -- apps that know their size, and X11 apps, are left to it
    for _, w in ipairs({ open("org.kde.konsole", 700, 400, false), open("xterm", 700, 400, false, { xwayland = true }) }) do close(w) end
    check(kept("org.kde.konsole") == "nothing" and kept("xterm") == "nothing", "sizes: nothing kept for apps that know their size")
    -- without the plugin's part nothing is kept or asked
    plugin.leaves_room = nil
    load_config(state)
    close(open("opera", 700, 400, false))
    check(kept("opera") == "nothing", "sizes: nothing kept without the plugin")
    plugin.leaves_room = function(address) return roomy[address] == true end
    os.remove(kept_file)

    state.windows = { kate, fox, old, big, was_max }
    for k in pairs(told) do told[k] = nil end
    load_config(state)
    check(tagged(big, "kirkshell-maximized") and box(big) == "9,9 1422x838",
          "as the plugin loads, a window open as big as the screen is maximized (" .. box(big) .. ")")
    check(told["0xd2"] == true and box(was_max) == "9,43 1422x804", "and an X11 app maximized before is told so")
    check(#kate.tags == 0 and untagged(fox) and #old.tags == 0 and told["0xb1"] == nil, "the others stay as they are")
    state.windows = windows_before

    -- edge to edge: no gap, no border, square corners
    write(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json", '{ "floatingMaximized": false }')
    load_config(state)
    check(rule_named("kirkshell-maximized-floating") ~= nil
          and rule_named("kirkshell-maximized-floating").match.tag == "kirkshell-maximized"
          and rule_named("kirkshell-maximized-floating").border_size == 0, "edge to edge: no border when maximized")
    kirkshell.toggle_maximize("0xa1")
    check(box(kate) == "0,34 1440x822", "edge to edge: all of the screen but the panel and title bar (" .. box(kate) .. ")")
    f = kirkshell.frame_of(kate)
    check(f.top == 34 and f.side == 0 and f.radius == 0, "edge to edge: frame known for the minimize animation")
    kirkshell.toggle_maximize("0xa1")
    check(box(kate) == "100,120 800x600", "edge to edge: and back")
    os.remove(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json")

    -- without the plugin: an app's request goes to Hyprland, and Kirkshell
    -- takes it over (Firefox and Chromium given no title bar in Kirkshell
    -- Settings: without the plugin every app gets one)
    state.kirkshell = nil
    write(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json", '{ "noTitleBar": ["firefox", "chromium"] }')
    load_config(state)
    check(rule_named("kirkshell-maximize-requests") == nil, "without the plugin Hyprland takes apps' requests")
    H.dispatched = {}
    state.active_window = fox
    hl.dispatch(hl.dsp.window.fullscreen({ window = fox, mode = "maximized", action = "toggle" }))
    run_timers()
    check(fox.fullscreen == 0 and box(fox) == "9,9 1422x838" and tagged(fox, "kirkshell-maximized"),
          "without the plugin: an app maximizing itself is maximized by Kirkshell (" .. box(fox) .. ")")
    hl.dispatch(hl.dsp.window.fullscreen({ window = fox, mode = "maximized", action = "toggle" }))
    run_timers()
    -- (Hyprland has put it in the middle of the screen by then)
    check(fox.fullscreen == 0 and box(fox) == "320,128 800x600" and untagged(fox),
          "and restored by it again, to its size from before (" .. box(fox) .. ")")
    -- a click on the restore button of an app as big as the screen that
    -- isn't maximized (Chrome opened that big before Kirkshell did this)
    fox.at, fox.size, fox.floating_size = { x = 9, y = 9 }, { x = 1422, y = 838 }, nil
    hl.dispatch(hl.dsp.window.fullscreen({ window = fox, mode = "maximized", action = "toggle" }))
    run_timers()
    check(fox.fullscreen == 0 and box(fox) == "240,142 960x570" and untagged(fox),
          "without the plugin: an app's button on a window as big as the screen makes it smaller (" .. box(fox) .. ")")
    -- but an app asking to be maximized as it opens is maximized
    local opening = window("0xc8", "chromium", { monitor = mon, at = { x = 9, y = 9 }, size = { x = 1422, y = 838 } })
    table.insert(state.windows, opening)
    hl.dispatch(hl.dsp.window.fullscreen({ window = opening, mode = "maximized", action = "toggle" }))
    run_timers()
    fire("window.open", opening)
    check(opening.fullscreen == 0 and box(opening) == "9,9 1422x838" and tagged(opening, "kirkshell-maximized"),
          "without the plugin: an app asking to be maximized as it opens is maximized (" .. box(opening) .. ")")
    -- an X11 window opening as big as the screen: without the plugin it
    -- can't be told from a menu or overlay, so it is left as it is
    local x11 = window("0xc9", "electron-app", { monitor = mon, xwayland = true, at = { x = 9, y = 43 },
                                                 size = { x = 1422, y = 804 } })
    table.insert(state.windows, x11)
    fire("window.open", x11)
    check(#x11.tags == 0 and box(x11) == "9,43 1422x804", "without the plugin: an X11 window opening big is left as it is")

    -- tiling mode: apps' requests ignored as they open, their button works
    write(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json", '{ "tiling": true }')
    state.kirkshell = plugin
    old.floating = false
    load_config(state)
    H.dispatched = {}
    kirkshell.app_maximize("0xb1", true, true)
    check(not dispatched("window.fullscreen"), "tiling: an app can't open maximized over the others")
    kirkshell.app_maximize("0xb1", true, false)
    d = dispatched("window.fullscreen")
    check(d and d.args.mode == "maximized", "tiling: an app's own maximize button works")
    -- (the button of an app that always hears it is maximized: a click each
    -- time)
    fox.floating, fox.fullscreen = false, 0
    kirkshell.app_maximize("0xf1", nil, false)
    check(fox.fullscreen == 1, "tiling: such an app's own button maximizes it")
    kirkshell.app_maximize("0xf1", nil, false)
    check(fox.fullscreen == 0, "tiling: and puts it back the next time")
    os.remove(env.XDG_CONFIG_HOME .. "/kirkshell/settings.json")
    old.floating, fox.floating = true, true
end

-- The window overview ------------------------------------------------------------
do
    local function events(prefix)
        local list = {}
        for _, d in ipairs(H.dispatched) do
            if d.dsp == "event" and tostring(d.args):sub(1, #prefix) == prefix then table.insert(list, d.args) end
        end
        return list
    end
    local function gesture(fingers, direction)
        for _, g in ipairs(H.gestures) do
            if g.fingers == fingers and g.direction == direction then return g end
        end
    end
    local left = monitor("DP-1", "Dell", true, { active_workspace = { id = 1 } })
    local right = monitor("DP-2", "LG", true, { x = 1440, active_workspace = { id = 2 } })
    local function window(address, mon, ws, extra)
        local w = { address = address, class = "app", floating = true, fullscreen = 0, pinned = false, mapped = true,
                    hidden = false, at = { x = 100, y = 120 }, size = { x = 800, y = 600 }, monitor = mon,
                    workspace = { id = ws } }
        for k, v in pairs(extra or {}) do w[k] = v end
        return w
    end
    local full = window("0xc1", left, 1, { fullscreen = 2, at = { x = 0, y = 0 }, size = { x = 1440, y = 900 } })
    local float = window("0xc2", left, 1)
    local tiled = window("0xc3", left, 1, { floating = false, at = { x = 8, y = 8.4 }, size = { x = 700, y = 840 } })
    local other = window("0xc4", left, 3)
    local minimized = window("0xc5", left, -98)
    local hidden = window("0xc6", left, 1, { hidden = true })
    local closing = window("0xc8", left, 1, { mapped = false })
    local there = window("0xc7", right, 2, { at = { x = 1600, y = 50 } })
    -- (Hyprland's own maximize: drawn with the tiled windows)
    local maxed = window("0xc9", left, 1, { floating = false, fullscreen = 1, at = { x = 0, y = 0 }, size = { x = 1440, y = 856 } })
    load_config({ live = true, monitors = { left, right },
                  windows = { full, float, tiled, other, minimized, hidden, closing, there, maxed } })

    for _, n in ipairs({ 3, 4 }) do
        for _, dir in ipairs({ "up", "down" }) do
            local g = gesture(n, dir)
            check(g and type(g.action) == "table" and g.action.start and g.action.update and g.action.finish,
                  string.format("%d fingers %s: the overview follows the fingers", n, dir))
        end
        local h = gesture(n, "horizontal")
        check(h and h.action == "workspace", n .. " fingers sideways still switch desktops")
    end

    local overlay
    for _, r in ipairs(H.layer_rules) do
        if r.match and r.match.namespace == "^kirkshell-overview$" then overlay = r end
    end
    check(overlay and overlay.no_anim == true, "the overview shows up and goes away without Hyprland's fade")

    local list = "0xc3:DP-1:8:8:700:840;0xc9:DP-1:0:0:1440:856;0xc2:DP-1:100:120:800:600;0xc7:DP-2:1600:50:800:600;"
        .. "0xc1:DP-1:0:0:1440:900"
    check(kirkshell.overview_windows() == list,
          "the windows of each screen's desktop, bottom to top (" .. kirkshell.overview_windows() .. ")")

    H.dispatched = {}
    local up = gesture(3, "up").action
    up.start({ phase = "start", direction = "UP", delta = { x = 0, y = -6 }, time_ms = 1000 })
    up.update({ phase = "update", direction = "UP", delta = { x = 1, y = -6 }, time_ms = 1000 })
    up.update({ phase = "update", direction = "UP", delta = { x = 0, y = -10.4 }, time_ms = 1008 })
    up.finish({ phase = "end", direction = "UP", cancelled = false, time_ms = 1020 })
    local ev = events("kirkshell-overview,")
    check(#ev == 4 and ev[1] == "kirkshell-overview,up," .. list, "a swipe up starts with where the windows are")
    check(ev[2] == "kirkshell-overview,move,-6,1000" and ev[3] == "kirkshell-overview,move,-16,1008",
          "then how far the fingers have gone, and when (" .. tostring(ev[3]) .. ")")
    check(ev[4] == "kirkshell-overview,end,done,1020", "and when they are lifted")

    H.dispatched = {}
    local down = gesture(4, "down").action
    down.start({ delta = { x = 0, y = 7 }, time_ms = 2000 })
    down.update({ delta = { x = 0, y = 7 }, time_ms = 2000 })
    down.finish({ cancelled = true, time_ms = 2010 })
    ev = events("kirkshell-overview,")
    check(#ev == 3 and ev[1] == "kirkshell-overview,down," .. list and ev[2] == "kirkshell-overview,move,7,2000"
          and ev[3] == "kirkshell-overview,end,cancel,2010", "a swipe down, counted from its own start")

    H.dispatched = {}
    local bind = H.binds["SUPER + W"]
    local r = bind and bind.fn()
    ev = events("kirkshell-overview,")
    check(#ev == 1 and ev[1] == "kirkshell-overview,toggle," .. list and r and r.dsp == "no_op",
          "Meta+W opens or closes it, with where the windows are")
    check(H.binds["XF86LaunchA"] ~= nil, "so does the Mission Control key")

    load_config({ live = true, monitors = { left }, windows = {} })
    check(kirkshell.overview_windows() == "", "no windows: an empty list")
end

-- Shortcuts -----------------------------------------------------------------------
-- Keys going down and up, as Hyprland 0.57 has it: a function that called the
-- panel (global) as a key went down is called once more as it goes up, and a
-- key that goes up is looked up among the binds there were when it went down.
do
    local function run(fn)
        if type(fn) == "function" then fn() else hl.dispatch(fn) end
    end
    local function down(keys)
        local key = { submap = H.submap, again = {} }
        H.keys[keys:match("%S+$")] = key
        for _, b in ipairs(H.all_binds) do
            if b.keys == keys and not b.opts.release and (b.submap == key.submap or b.opts.submap_universal) then
                local before = #H.dispatched
                run(b.fn)
                for i = before + 1, #H.dispatched do
                    if type(b.fn) == "function" and H.dispatched[i].dsp == "global" then table.insert(key.again, b.fn) break end
                end
            end
        end
    end
    local function up(name)
        local key = H.keys[name]
        H.keys[name] = nil
        for _, fn in ipairs(key.again) do fn() end
        for _, b in ipairs(H.all_binds) do
            if b.keys == name and b.opts.release and (b.submap == key.submap or b.opts.submap_universal) then run(b.fn) end
        end
    end
    -- what the panel was asked, in order
    local function asked()
        local list = {}
        for _, d in ipairs(H.dispatched) do
            if d.dsp == "global" then table.insert(list, (d.args:gsub("^kirkshell:", ""))) end
        end
        return table.concat(list, " ")
    end
    local function start(state)
        load_config(state or {})
        H.dispatched, H.exec = {}, {}
    end

    for _, alt in ipairs({ "Alt_L", "Alt_R" }) do
        start()
        down(alt) down("ALT + Tab") up("Tab") down("ALT + Tab") up("Tab") down("ALT + SHIFT + Tab") up("Tab")
        check(asked() == "switcher-next switcher-next switcher-prev" and H.submap == "kirkshell-switcher",
              "Alt+Tab opens the switcher and moves on in it (" .. asked() .. ")")
        up(alt)
        check(asked():match("^switcher%-next switcher%-next switcher%-prev switcher%-accept$") and H.submap == nil,
              "letting go of " .. alt .. " picks the window (" .. asked() .. ")")
    end

    start()
    down("Alt_L") down("ALT + Tab")
    H.keys["Alt_L"] = nil -- (nothing is called for Alt while Tab is held)
    up("Tab")
    check(asked() == "switcher-next switcher-accept" and H.submap == nil, "also with Alt let go before Tab (" .. asked() .. ")")

    start()
    down("Alt_L") down("ALT + Tab") up("Tab") down("ALT + Escape")
    check(H.submap == nil, "Escape closes the switcher")
    up("Escape") up("Alt_L")
    check(asked() == "switcher-next switcher-cancel", "without picking a window as Alt is let go (" .. asked() .. ")")

    start()
    down("Alt_L") up("Alt_L") down("Tab") up("Tab")
    check(#H.dispatched == 0, "Alt and Tab on their own do nothing")

    -- The volume and brightness keys: the panel does it, or programs do
    for key, t in pairs({
        XF86AudioRaiseVolume = { "volume-up", "wpctl set%-volume .* 5%%%+$" },
        XF86AudioLowerVolume = { "volume-down", "wpctl set%-volume .* 5%%%-$" },
        XF86AudioMute = { "volume-mute", "wpctl set%-mute @DEFAULT_AUDIO_SINK@ toggle$" },
        XF86AudioMicMute = { "mic-mute", "wpctl set%-mute @DEFAULT_AUDIO_SOURCE@ toggle$" },
        XF86MonBrightnessUp = { "brightness-up", "^brightnessctl .* set 5%%%+$" },
        XF86MonBrightnessDown = { "brightness-down", "^brightnessctl .* set 5%%%-$" },
        XF86KbdBrightnessUp = { "keyboard-light-up", "^brightnessctl .*kbd_backlight.* set 5%%%+$" },
        XF86KbdBrightnessDown = { "keyboard-light-down", "^brightnessctl .*kbd_backlight.* set 5%%%-$" },
    }) do
        start({ layers = { { namespace = "kirkshell-panel" } } })
        check(H.binds[key].opts.locked, key .. " works on the lock screen")
        down(key) up(key)
        check(#H.exec == 0 and asked():match("^" .. t[1]:gsub("%-", "%%-") .. "%f[ \0]"), key .. " asks the panel (" .. asked() .. ")")
        start()
        down(key) up(key)
        check(#H.exec == 1 and H.exec[1]:match(t[2]) and #H.dispatched == 0,
              key .. " runs a program without the panel, once (" .. table.concat(H.exec, ", ") .. ")")
    end
end

-- JSON writing --------------------------------------------------------------------
do
    local json = require("kirkshell.json")
    local value = { name = 'a "quoted"\\ name\nwith lines \1 and ü', list = { 1, 2.5, -0.25, true, false },
                    empty = json.array(), nested = { x = 1 } }
    local back = json.decode(json.encode(value))
    check(back and back.name == value.name, "strings survive writing and reading")
    check(back and back.list[2] == 2.5 and back.list[3] == -0.25 and back.list[4] == true, "numbers and lists survive")
    check(json.encode(json.array()) == "[]" and json.encode({}) == "{}", "empty lists and tables")
    check(json.encode({ b = 1, a = 2 }) == '{"a":2,"b":1}', "keys in order")
    local path = tmp .. "/written.json"
    check(json.write(path, value) and json.read(path).nested.x == 1, "json.write saves a file")
end

-- Meta+D shows the desktop, and brings back the windows that are still hidden --
do
    local function window(address) return { address = address, workspace = { id = 1, name = "1" } } end
    local a, b, c = window("0xa"), window("0xb"), window("0xc")
    local state = { live = true, windows = { a, b }, active_window = a }
    load_config(state)
    hl.get_windows = function(filter)
        local list = {}
        for _, w in ipairs(state.windows) do
            if w.workspace.id == filter.workspace then table.insert(list, w) end
        end
        return list
    end
    hl.dispatch = function(d)
        local t = type(d) == "table" and d.args
        if d.dsp == "window.move" then
            local desktop = t.workspace == "special:desktop"
            t.window.workspace = { id = desktop and -99 or t.workspace, name = tostring(t.workspace) }
            if desktop and state.active_window == t.window then state.active_window = nil end
        elseif d.dsp == "focus" then
            state.active_window = t.window
        end
    end
    local function where() return a.workspace.name .. " " .. b.workspace.name .. " " .. c.workspace.name end
    kirkshell.show_desktop()
    check(where() == "special:desktop special:desktop 1" and state.active_window == nil, "Meta+D hides the windows")
    kirkshell.show_desktop()
    check(where() == "1 1 1", "Meta+D brings them back")
    check(state.active_window == a, "and the one that was active is again")
    kirkshell.show_desktop()
    table.insert(state.windows, c)
    state.active_window = c
    kirkshell.show_desktop()
    check(where() == "1 1 1" and state.active_window == c, "one opened meanwhile stays the active one")
    kirkshell.show_desktop()
    for _, w in ipairs(state.windows) do kirkshell.activate(w.address) end
    check(where() == "1 1 1", "the panel brings them back too")
    kirkshell.show_desktop()
    check(where() == "special:desktop special:desktop special:desktop", "after which Meta+D hides them again")
    fire("workspace.active", { id = 2 })
    check(where() == "1 1 1", "going to another desktop brings them back")
end

if tmp:match("^/tmp/lua_") then os.execute("rm -rf '" .. tmp .. "'") end
print(string.format("%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
