-- Reads the settings Plasma already keeps, so Kirkshell looks and behaves
-- the same way: colors (kdeglobals), keyboard layout (kxkbrc) and mouse,
-- touchpad and cursor settings (kcminputrc).

local M = {}

local home = os.getenv("HOME") or ""
local config_home = os.getenv("XDG_CONFIG_HOME")
if not config_home or config_home == "" then config_home = home .. "/.config" end
M.config_home = config_home

local function config_dirs()
    local dirs = { config_home }
    local xdg = os.getenv("XDG_CONFIG_DIRS")
    if not xdg or xdg == "" then xdg = "/etc/xdg" end
    for dir in xdg:gmatch("[^:]+") do table.insert(dirs, dir) end
    return dirs
end

-- Parse one KConfig (INI) file into { ["Group"] = { key = value } }.
-- Nested groups such as [Libinput][1267][12868][Touchpad] keep their
-- brackets joined, e.g. "Libinput][1267][12868][Touchpad".
local function parse(path, into)
    local f = io.open(path, "r")
    if not f then return into end
    local group = nil
    for raw in f:lines() do
        local line = raw:gsub("\r$", "")
        local g = line:match("^%[(.*)%]%s*$")
        if g then
            group = g
            into[group] = into[group] or {}
        elseif group and not line:match("^%s*[#;]") then
            local k, v = line:match("^([^=]+)=(.*)$")
            if k then
                k = k:gsub("%s+$", ""):gsub("%[%$[ie]+%]$", "")
                -- user files win: only set if a more important file has not
                if into[group][k] == nil then into[group][k] = v end
            end
        end
    end
    f:close()
    return into
end

-- Read a KDE config file the way KDE apps do: the user's copy first, then
-- the system-wide defaults (for example the ones Kirkus installs in /etc/xdg).
function M.read(name)
    local data = {}
    for _, dir in ipairs(config_dirs()) do parse(dir .. "/" .. name, data) end
    return data
end

function M.get(data, group, key, default)
    local g = data[group]
    if g == nil or g[key] == nil or g[key] == "" then return default end
    return g[key]
end

function M.bool(value, default)
    if value == nil then return default end
    value = tostring(value):lower()
    if value == "true" or value == "1" or value == "yes" or value == "on" then return true end
    if value == "false" or value == "0" or value == "no" or value == "off" then return false end
    return default
end

-- "155,110,243" or "#9b6ef3" -> "9b6ef3" (nil if it cannot be read)
function M.hex(value)
    if not value then return nil end
    local r, g, b = value:match("^%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)")
    if r then
        return string.format("%02x%02x%02x", tonumber(r) % 256, tonumber(g) % 256, tonumber(b) % 256)
    end
    local h = value:match("^%s*#(%x%x%x%x%x%x)")
    if h then return h:lower() end
    return nil
end

-- Kirkus palette and the accent color to start with (purple), used when the
-- color scheme does not say otherwise.
M.kirkus = {
    ink = "16171b",
    bone = "f3efe6",
    purple = "9b6ef3",
    graphite = "2e2f34",
    window = "1f2025",
    muted = "a29e95",
}

-- Colors for window borders and the like, from the active color scheme.
function M.colors()
    local g = M.read("kdeglobals")
    local k = M.kirkus
    local selection = M.hex(M.get(g, "Colors:Selection", "BackgroundNormal"))
    local accent = M.hex(M.get(g, "General", "AccentColor")) or selection or k.purple
    local window = M.hex(M.get(g, "Colors:Window", "BackgroundNormal")) or k.window
    local r, green, b = window:match("(%x%x)(%x%x)(%x%x)")
    return {
        accent = accent,
        window = window,
        -- (as the shell tells light and dark colors apart, Theme.qml)
        dark = 0.299 * tonumber(r, 16) + 0.587 * tonumber(green, 16) + 0.114 * tonumber(b, 16) < 127.5,
        view = M.hex(M.get(g, "Colors:View", "BackgroundNormal")) or k.ink,
        text = M.hex(M.get(g, "Colors:Window", "ForegroundNormal")) or k.bone,
        muted = M.hex(M.get(g, "Colors:Window", "ForegroundInactive")) or k.muted,
        -- behind selected words, and the words themselves
        selection = selection or accent,
        accent_text = M.hex(M.get(g, "Colors:Selection", "ForegroundNormal")) or k.ink,
    }
end

-- Keyboard layout from Plasma's keyboard settings (kxkbrc).
function M.keyboard()
    local x = M.read("kxkbrc")
    local i = M.read("kcminputrc")
    local kb = {}
    if M.bool(M.get(x, "Layout", "Use"), false) then
        kb.layout = M.get(x, "Layout", "LayoutList")
        kb.variant = M.get(x, "Layout", "VariantList")
        kb.model = M.get(x, "Layout", "Model")
    end
    local reset = M.bool(M.get(x, "Layout", "ResetOldOptions"), false)
    if reset then kb.options = M.get(x, "Layout", "Options") end
    -- whole numbers for Hyprland (Plasma may save "25.0")
    local function whole(v)
        v = tonumber(v or "")
        if v then return math.floor(v + 0.5) end
    end
    kb.repeat_delay = whole(M.get(i, "Keyboard", "RepeatDelay"))
    kb.repeat_rate = whole(M.get(i, "Keyboard", "RepeatRate"))
    -- "repeat", "accent" (Plasma's accent menu: just repeat here) or "nothing"
    if M.get(i, "Keyboard", "KeyRepeat") == "nothing" then kb.repeat_rate = 0 end
    -- Plasma: 0 = turn NumLock on, 1 = off, 2 = leave unchanged
    local numlock = M.get(i, "Keyboard", "NumLock")
    if numlock == "0" then kb.numlock = true elseif numlock == "1" then kb.numlock = false end
    return kb
end

-- Hyprland's name for an input device: lower case, with dashes for spaces
-- and commas.
function M.device_name(name)
    return (tostring(name):lower():gsub("[ \n,]", "-"))
end

-- Per-device mouse and touchpad settings Plasma saved, as Hyprland device
-- settings. Plasma keeps them under [Libinput][vendor][product][name]; each
-- entry also says which vendor and product (numbers) it was saved for:
-- { settings = { name = ..., natural_scroll = ..., ... }, vendor, product }.
function M.pointer_devices()
    local i = M.read("kcminputrc")
    local devices = {}
    local groups = {}
    for group in pairs(i) do table.insert(groups, group) end
    table.sort(groups)
    for _, group in ipairs(groups) do
        local keys = i[group]
        local parts = {}
        for part in (group .. "]["):gmatch("(.-)%]%[") do table.insert(parts, part) end
        if parts[1] == "Libinput" and #parts >= 4 then
            local name = M.device_name(table.concat(parts, "][", 4))
            local d = { name = name }
            local function flag(key, field)
                local v = M.bool(keys[key], nil)
                if v ~= nil then d[field] = v end
            end
            flag("TapToClick", "tap_to_click")
            flag("NaturalScroll", "natural_scroll")
            flag("DisableWhileTyping", "disable_while_typing")
            flag("LeftHanded", "left_handed")
            flag("MiddleButtonEmulation", "middle_button_emulation")
            flag("TapAndDrag", "tap_and_drag")
            flag("Enabled", "enabled")
            local lock = M.bool(keys["TapDragLock"], nil)
            if lock ~= nil then d.drag_lock = lock and 1 or 0 end
            local accel = tonumber(keys["PointerAcceleration"] or "")
            if accel then d.sensitivity = math.max(-1, math.min(1, accel)) end
            local profile = keys["PointerAccelerationProfile"]
            if profile == "1" then d.accel_profile = "flat" elseif profile == "2" then d.accel_profile = "adaptive" end
            local scroll = tonumber(keys["ScrollFactor"] or "")
            if scroll then d.scroll_factor = scroll end
            local click = keys["ClickMethod"]
            if click == "2" then d.clickfinger_behavior = true elseif click == "1" then d.clickfinger_behavior = false end
            local method = ({ ["0"] = "no_scroll", ["1"] = "2fg", ["2"] = "edge", ["4"] = "on_button_down" })[keys["ScrollMethod"] or ""]
            if method then d.scroll_method = method end
            if keys["LmrTapButtonMap"] ~= nil then
                d.tap_button_map = M.bool(keys["LmrTapButtonMap"], false) and "lmr" or "lrm"
            end
            local count = 0
            for _ in pairs(d) do count = count + 1 end
            if count > 1 then
                table.insert(devices, { settings = d, vendor = tonumber(parts[2]), product = tonumber(parts[3]) })
            end
        end
    end
    return devices
end

-- Kirkshell's own settings (~/.config/kirkshell/settings.json, which the
-- panel writes), or an empty table.
local settings_cache = nil
function M.settings()
    if settings_cache == nil then
        local json = require("kirkshell.json")
        local s = json.read(config_home .. "/kirkshell/settings.json")
        settings_cache = type(s) == "table" and s or {}
    end
    return settings_cache
end

function M.setting_number(key, default)
    local v = M.settings()[key]
    return type(v) == "number" and v or default
end

function M.setting_bool(key, default)
    local v = M.settings()[key]
    if type(v) == "boolean" then return v end
    return default
end

-- A list of words from Kirkshell's settings (empty if there is none)
function M.setting_list(key)
    local v = M.settings()[key]
    local list = {}
    if type(v) == "table" then
        for _, x in ipairs(v) do
            if type(x) == "string" then table.insert(list, x) end
        end
    end
    return list
end

return M
