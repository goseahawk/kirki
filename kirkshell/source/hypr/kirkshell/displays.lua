-- Screens: the settings saved on the Displays page of Kirkshell Settings
-- (~/.config/kirkshell/displays.json), and the laptop lid. Closing the lid
-- while another screen is on turns the laptop screen off and leaves the
-- other screens on, so the laptop can be used like a desktop computer; it
-- stays awake then (see "The lid and sleep" below). Opening the lid turns
-- the laptop screen back on, and the others too if they had gone dark.
--
-- displays.json:
--   "outputs": { "<screen>": { "name": "HDMI-A-1", "description": "...",
--                "enabled": true, "mode": "1920x1080@60", "scale": 1.25,
--                "transform": 0, "mirror": "<screen>" } }
--   "layouts": { "<screen>|<screen>": { "<screen>": { "x": 0, "y": 0 } } }
-- A screen is saved under its make, model and serial number (Hyprland's
-- "description"), so its settings follow it from port to port; layouts are
-- saved for each set of screens that are on together.

local json = require("kirkshell.json")
local kde = require("kirkshell.kde")
local K = kirkshell
local noop = hl.dsp.no_op

K.displays_file = kde.config_home .. "/kirkshell/displays.json"

local function load()
    local data = json.read(K.displays_file)
    if type(data) ~= "table" then data = {} end
    if type(data.outputs) ~= "table" then data.outputs = {} end
    if type(data.layouts) ~= "table" then data.layouts = {} end
    return data
end

-- The laptop's own screen
function K.is_internal_screen(name)
    name = tostring(name or "")
    return name:match("^eDP") ~= nil or name:match("^LVDS") ~= nil or name:match("^DSI") ~= nil
end

-- Hyprland's stand-in for when no real screen is on: not a screen
local function is_stand_in(name)
    return name == "FALLBACK"
end

-- A monitor plugged into the computer: not the laptop's own screen, or a
-- screen that only exists inside Hyprland
local function is_monitor(name)
    name = tostring(name or "")
    return not K.is_internal_screen(name) and not is_stand_in(name) and name:match("^HEADLESS") == nil
end

-- Keys screens are saved under: the description, with the port added when two
-- connected screens share one (two of the same model without serial numbers).
local function screen_keys(mons)
    local count = {}
    for _, m in ipairs(mons) do
        local d = m.description ~= "" and m.description or m.name
        count[d] = (count[d] or 0) + 1
    end
    local keys = {}
    for _, m in ipairs(mons) do
        local d = m.description ~= "" and m.description or m.name
        keys[m.name] = count[d] > 1 and (d .. " (" .. m.name .. ")") or d
    end
    return keys
end
K.screen_keys = screen_keys

-- Sorted byte by byte (Lua's own string order depends on the language
-- setting), the same way Kirkshell Settings sorts them.
local function bytes_before(a, b)
    for i = 1, math.min(#a, #b) do
        local x, y = a:byte(i), b:byte(i)
        if x ~= y then return x < y end
    end
    return #a < #b
end

local function layout_key(keys_on)
    table.sort(keys_on, bytes_before)
    return table.concat(keys_on, "|")
end
K.layout_key = layout_key

-- Is the lid closed? true, false, or nil when there is no lid. The last lid
-- event says; before there is one (at login, after a config reload) the
-- kernel's lid state does.
local lid_file = nil
local lid_event = nil
function K.lid_closed()
    if lid_event ~= nil then return lid_event end
    if not lid_file then
        for _, name in ipairs({ "LID0", "LID", "LID1", "LID2", "LIDD" }) do
            local f = io.open("/proc/acpi/button/lid/" .. name .. "/state", "r")
            if f then
                f:close()
                lid_file = "/proc/acpi/button/lid/" .. name .. "/state"
                break
            end
        end
    end
    local text
    if lid_file then
        local f = io.open(lid_file, "r")
        if f then
            text = f:read("a")
            f:close()
        end
    else
        local p = io.popen("cat /proc/acpi/button/lid/*/state 2>/dev/null")
        if p then
            text = p:read("a")
            p:close()
        end
    end
    text = text or ""
    if text:match("closed") then return true end
    if text:match("open") then return false end
    return nil
end

local function mode_of(saved)
    if type(saved.mode) == "string" and saved.mode:match("^%d+x%d+") then return saved.mode end
    return "preferred"
end

local function scale_of(saved)
    if type(saved.scale) == "number" and saved.scale >= 0.25 and saved.scale <= 4 then return saved.scale end
    return "auto"
end

local function transform_of(saved)
    local t = saved.transform
    if type(t) == "number" and t >= 0 and t <= 7 then return math.floor(t) end
    return 0
end

-- ---- The lid and sleep
-- logind (part of systemd) puts the computer to sleep when the lid is closed
-- and it sees no monitor in use. But it only counts a monitor while its
-- picture is on: with the lid closed, the computer went to sleep as soon as
-- the screens turned off after it was left alone (or at the next key press
-- after that). So while a monitor is in use, Kirkshell holds logind off the
-- lid (kirkshell-lid.service holds a "handle-lid-switch" inhibitor lock) and
-- handles the lid itself:
--   * A monitor in use: the computer stays awake when the lid is closed,
--     whether the monitor's picture is on or off.
--   * The monitor goes away while the lid is closed (unplugged, or asleep
--     and no longer reported): the computer stays awake, with the laptop
--     screen left off, so it is there when the monitor comes back. On battery
--     it goes to sleep a minute after the last key press ("kirkshell idle
--     lid-alone", in the idle settings).
--   * The lid opens without a monitor: the lid is logind's again, so closing
--     it puts the computer to sleep, as usual.
--   * Logging out with the lid closed: Hyprland turns the monitors off as it
--     quits, so the lid stays held until the login screen has one on
--     (bin/kirkshell-lid).

local LID_SERVICE = "kirkshell-lid.service"
-- kirkshell-lid.service was started (true) or stopped (false). When the
-- settings are reloaded while Hyprland runs it may be running: nil, look
-- it up when it matters.
local lid_held = false
if #(hl.get_monitors({ all = true }) or {}) > 0 then lid_held = nil end

local function lid_service_running()
    local p = io.popen("systemctl --user is-active " .. LID_SERVICE .. " 2>/dev/null")
    if not p then return false end
    local state = p:read("a") or ""
    p:close()
    return state:match("^activ") ~= nil
end

-- Is the computer kept awake with the lid closed for a monitor that went away?
local function kept_awake(closed, monitors_on)
    if closed ~= true or monitors_on > 0 then return false end
    if lid_held == nil then lid_held = lid_service_running() end -- (the settings were reloaded)
    return lid_held
end

local function hold_lid(on)
    -- (starting it again when it should run already does nothing, but brings
    -- it back if it was stopped some other way)
    if lid_held == on and not on then return end
    lid_held = on
    hl.exec_cmd("systemctl --user " .. (on and "start " or "stop ") .. LID_SERVICE)
end

-- Screens this file has set a rule for since the config was (re)loaded
local touched = {}

-- Work out which screens are on, where they go and how they are set, and
-- apply it. lid: true (closed), false (open), or nil to look it up. gone:
-- the name of a screen that is going away (Hyprland still lists it while it
-- says so).
-- The display settings call this after saving: hyprctl dispatch 'kirkshell.apply_displays()'
function K.apply_displays(lid, gone)
    local mons = {}
    for _, m in ipairs(hl.get_monitors({ all = true }) or {}) do
        if m.name ~= gone and not is_stand_in(m.name) then table.insert(mons, m) end
    end
    if #mons == 0 then return noop() end
    local closed = lid
    if closed == nil then closed = K.lid_closed() end

    local data = load()
    local keys = screen_keys(mons)
    local by_key = {}
    for _, m in ipairs(mons) do by_key[keys[m.name]] = m end

    local want, others, monitors_on = {}, 0, 0
    for _, m in ipairs(mons) do
        local saved = data.outputs[keys[m.name]] or {}
        want[m.name] = saved.enabled ~= false
        if want[m.name] and not K.is_internal_screen(m.name) then others = others + 1 end
        if want[m.name] and is_monitor(m.name) then monitors_on = monitors_on + 1 end
    end
    -- Lid closed and another screen on, or kept awake for a monitor that went
    -- away: the laptop screen goes off.
    local kept = kept_awake(closed, monitors_on)
    if closed and (others > 0 or kept) then
        for _, m in ipairs(mons) do
            if K.is_internal_screen(m.name) then want[m.name] = false end
        end
    end
    -- Never leave every screen off (but a closed lid's screen stays off).
    local any = false
    for _, on in pairs(want) do any = any or on end
    if not any and not kept then
        for _, m in ipairs(mons) do want[m.name] = true end
    end

    -- Where the screens go: as arranged for this set of screens, if it was.
    local on_keys = {}
    for _, m in ipairs(mons) do
        if want[m.name] then table.insert(on_keys, keys[m.name]) end
    end
    local layout = data.layouts[layout_key(on_keys)]
    if type(layout) ~= "table" then layout = {} end

    -- Screens without saved settings keep whatever other rules say (the
    -- defaults, or your own hl.monitor lines), unless they have to go off.
    for _, m in ipairs(mons) do
        local key = keys[m.name]
        local saved = data.outputs[key]
        local pos = layout[key]
        if type(pos) ~= "table" or type(pos.x) ~= "number" or type(pos.y) ~= "number" then pos = nil end
        local source = saved and type(saved.mirror) == "string" and by_key[saved.mirror] or nil
        if source and (source.name == m.name or not want[source.name]) then source = nil end

        if saved or pos or source or not want[m.name] or touched[m.name] then
            local rule = { output = m.name, disabled = not want[m.name] }
            if saved then
                rule.mode = mode_of(saved)
                rule.scale = scale_of(saved)
                rule.transform = transform_of(saved)
            end
            if pos then
                rule.position = string.format("%dx%d", math.floor(pos.x), math.floor(pos.y))
            elseif saved or touched[m.name] then
                rule.position = "auto"
            end
            if source then
                rule.mirror = source.name
            elseif touched[m.name] or saved then
                rule.mirror = ""
            end
            touched[m.name] = true
            hl.monitor(rule)
        end
    end

    -- The lid is held off logind while a monitor is on, and while kept awake
    -- with the lid closed; once the lid is open again, it is logind's.
    -- (Only on a laptop: nothing to hold without a lid.)
    if closed ~= nil then hold_lid(monitors_on > 0 or kept) end
    return noop()
end

-- At startup, before Hyprland knows the screens: their saved settings, so
-- they come up right away with the saved resolution and scale.
for key, saved in pairs(load().outputs) do
    if type(saved) == "table" then
        local output
        if type(saved.description) == "string" and saved.description ~= "" and not key:match(" %([^)]*%)$") then
            output = "desc:" .. saved.description
        elseif type(saved.name) == "string" and saved.name ~= "" then
            output = saved.name
        end
        if output then
            hl.monitor({
                output = output,
                mode = mode_of(saved),
                scale = scale_of(saved),
                transform = transform_of(saved),
                position = "auto",
                disabled = saved.enabled == false and not K.is_internal_screen(saved.name),
            })
        end
    end
end

-- Lid switch (works on the lock screen too)
hl.bind("switch:on:Lid Switch", function()
    lid_event = true
    return K.apply_displays(true)
end, { locked = true })
hl.bind("switch:off:Lid Switch", function()
    lid_event = false
    K.apply_displays(false)
    -- Opening the lid counts as using the computer, as a key press does
    -- (Hyprland doesn't count the lid): the screens come on, and turn off
    -- again after the usual time.
    hl.dispatch(hl.dsp.force_idle(0))
    hl.dispatch(hl.dsp.dpms({ action = "enable" }))
    return noop()
end, { locked = true })

-- A screen turned on again keeps the picture it had when it was turned off:
-- if the laptop screen went off while the screens were dark (the lid closed
-- after they turned off), it would come back black when the lid opens, and
-- a key press wouldn't help once the other screens were on again. So it gets
-- its picture back, unless the other screens are dark too (then a key press
-- turns them all on).
local function laptop_picture_back(name)
    if K.lid_closed() == true then return end
    local screen, others, others_on = nil, 0, false
    for _, m in ipairs(hl.get_monitors({ all = true }) or {}) do
        if m.enabled ~= false then
            if m.name == name then
                screen = m
            elseif not is_stand_in(m.name) then
                others = others + 1
                others_on = others_on or m.dpms_status ~= false
            end
        end
    end
    if not screen or screen.dpms_status ~= false or (others > 0 and not others_on) then return end
    hl.dispatch(hl.dsp.dpms({ action = "enable", monitor = name }))
end

-- Screens plugged in or out, and the start of the session
hl.on("hyprland.start", function() K.apply_displays() end)
hl.on("monitor.added", function(mon)
    K.apply_displays()
    -- (once Hyprland has finished turning the screen on; a screen came on, so
    -- Hyprland is running, not just checking these settings: a timer is safe)
    if mon and K.is_internal_screen(mon.name) and K.lid_closed() ~= true then
        local name = mon.name
        hl.timer(function() laptop_picture_back(name) end, { timeout = 300, type = "oneshot" })
    end
end)
hl.on("monitor.removed", function(mon) K.apply_displays(nil, mon and mon.name) end)

-- hyprland.lua also calls K.apply_displays() once your own settings are
-- loaded: after a config reload the screens are known already.
