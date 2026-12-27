-- Windows float and get title bars with minimize, maximize and close
-- buttons, like on Plasma. Meta+arrow keys snap a window to half or a
-- quarter of the screen (Plasma's quick tiling).
--
-- settings.json: "tiling": true tiles windows instead of floating them
-- (Meta+T floats or tiles a single window either way), "titleBars": false
-- turns the title bars off, and "floatingMaximized": false makes maximized
-- windows fill the screen edge to edge, as in Plasma (by default they float
-- with a gap round them, like the panel).

local json = require("kirkshell.json")
local kde = require("kirkshell.kde")
local K = kirkshell
local noop = hl.dsp.no_op

-- A function the kirkshell-minimize plugin gives, if it is loaded
local function plugin_fn(name)
    local p = hl.plugin.kirkshell
    return type(p) == "table" and p[name] or nil
end

K.tiling = kde.setting_bool("tiling", false)
local want_title_bars = kde.setting_bool("titleBars", true)
K.floating_maximized = kde.setting_bool("floatingMaximized", true)
-- The gap round maximized and quick-tiled windows: the same as the panel's
-- (quickshell/panel/Panel.qml).
K.window_gap = K.floating_maximized and 8 or 0

if K.tiling then
    -- Apps asking to be maximized on start would cover the tiling layout.
    -- (With the kirkshell-minimize plugin, their maximize buttons still work:
    -- it passes the requests on to kirkshell.app_maximize() below.)
    hl.window_rule({
        name = "kirkshell-no-maximize-requests",
        match = { class = ".*" },
        suppress_event = "maximize",
    })
else
    hl.window_rule({
        name = "kirkshell-float",
        match = { class = ".*" },
        float = true,
    })
    if not K.floating_maximized then
        -- No gaps round maximized (and tiled) windows
        hl.config({ general = { gaps_in = 0, gaps_out = 0 } })
    end
    if hl.plugin.kirkshell ~= nil then
        -- Kirkshell maximizes floating windows itself (see Maximize below), so
        -- Hyprland leaves apps' requests to be maximized to it: the
        -- kirkshell-minimize plugin passes them on to kirkshell.app_maximize().
        hl.window_rule({
            name = "kirkshell-maximize-requests",
            match = { class = ".*" },
            suppress_event = "maximize",
        })
    end
end

-- Maximized windows keep this gap from the screen's edges and the panel (and
-- new windows are placed inside it).
hl.config({ general = { float_gaps = K.window_gap } })

if not K.floating_maximized then
    -- Maximized windows fill the screen edge to edge, as in Plasma: tiled ones
    -- (maximized by Hyprland) and floating ones (by Kirkshell, see below).
    hl.window_rule({
        name = "kirkshell-maximized",
        match = { fullscreen_state_internal = 1 },
        rounding = 0,
        border_size = 0,
    })
    hl.window_rule({
        name = "kirkshell-maximized-floating",
        match = { tag = "kirkshell-maximized" },
        rounding = 0,
        border_size = 0,
    })
end

-- Title bars ----------------------------------------------------------------
-- They come from Hyprland's own title bar plugin (hyprbars), which has to be
-- built for the Hyprland version installed: `kirkshell titlebars` does that
-- (the installer runs it, and it runs again after Hyprland updates).

local state_home = os.getenv("XDG_STATE_HOME")
if not state_home or state_home == "" then state_home = (os.getenv("HOME") or "") .. "/.local/state" end
local plugin_dir = state_home .. "/kirkshell/plugins"
local plugin = plugin_dir .. "/hyprbars.so"

local function first_line(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local line = f:read("l")
    f:close()
    return line
end

-- Load it only if it was built for the Hyprland that is running: a plugin
-- built for another version would not load.
if want_title_bars and first_line(plugin_dir .. "/hyprbars.version") == hl.version() and first_line(plugin) ~= nil then
    hl.plugin.load(plugin)
end

local border = K.border_size or 1
-- How far a window's frame reaches past its contents: the title bar on top,
-- the border all round. Quick tiling uses it to line windows up.
K.frame = { top = border, side = border }

-- Windows that get no title bar from Kirkshell: apps that draw their own
-- (the kirkshell-minimize plugin goes by what each app asks for, as Plasma
-- and GNOME do), small helper windows, picture in picture, and the
-- exceptions made in Kirkshell Settings ("noTitleBar" and "withTitleBar" in
-- settings.json) or with kirkshell.no_title_bar() below. The plugin works it
-- out and tags those windows (NO_TITLE_TAG); one rule takes the title bar
-- away. (Rules on the class and the title too would go wrong when the tag
-- changes: see plugins/minimize/main.cpp.)
local NO_TITLE_TAG = "kirkshell-no-title-bar"
local helper_classes = { "hyprland-share-picker", "hyprland-dialog", "org.kde.plasma.emojier" }
local helper_titles = { "Picture-in-Picture", "Picture in picture" }
local user_patterns = {} -- from kirkshell.no_title_bar()
local by_plugin = false -- the plugin decides
local fallback_none = {} -- without the plugin: classes (in small letters) that get none

local function regex_escape(s)
    return (s:gsub("[%^%$%(%)%.%[%]%*%+%?{}|\\]", "\\%0"))
end

-- Tell the plugin the exceptions (again after kirkshell.no_title_bar())
local function tell_plugin()
    local f = plugin_fn("title_bars")
    if not f then return false end
    return (pcall(f, {
        helpers = helper_classes,
        helper_titles = helper_titles,
        without = kde.setting_list("noTitleBar"),
        with = kde.setting_list("withTitleBar"),
        without_matching = user_patterns,
    }))
end

local function font_px(spec)
    -- KDE fonts read "Family,points,pixels,..." (points -1 when pixels are set)
    local pt, px = spec:match("^[^,]*,([%-%d.]+),([%-%d]+)")
    pt, px = tonumber(pt), tonumber(px)
    if pt and pt > 0 then return math.floor(pt * 96 / 72 + 0.5) end
    if px and px > 0 then return px end
    return 13
end

if hl.plugin.hyprbars ~= nil then
    local g = kde.read("kdeglobals")
    local c = kde.colors()
    local bar = kde.hex(kde.get(g, "WM", "activeBackground")) or c.window
    local text = kde.hex(kde.get(g, "WM", "activeForeground")) or c.text
    local bar_inactive = kde.hex(kde.get(g, "WM", "inactiveBackground")) or bar
    local text_inactive = kde.hex(kde.get(g, "WM", "inactiveForeground")) or c.muted
    -- the close button in the accent color, its cross in the color text
    -- has on the accent (as on selected items)
    local close = c.accent
    local close_glyph = c.accent_text

    local font = kde.get(g, "WM", "activeFont") or kde.get(g, "General", "font") or "Google Sans,10"
    local family = font:match("^([^,]+)") or "Google Sans"
    local weight = tonumber(font:match("^[^,]*,[^,]*,[^,]*,[^,]*,(%d+)") or "")
    -- Qt 6 weights run 100-900, Qt 5 ones 0-99 (75 = bold)
    local bold = weight and ((weight > 100 and weight >= 600) or (weight <= 100 and weight >= 63))

    -- (the title a little quieter than the window's text)
    local height = 34
    hl.config({
        plugin = {
            hyprbars = {
                enabled = true,
                bar_height = height,
                bar_color = "rgb(" .. bar .. ")",
                col = { text = "rgba(" .. text .. "e0)" },
                bar_text_font = family,
                bar_text_size = font_px(font),
                bar_text_weight = bold and "bold" or "medium",
                bar_text_align = "center",
                bar_title_enabled = true,
                bar_buttons_alignment = "right",
                bar_part_of_window = true,
                bar_precedence_over_border = true,
                bar_padding = 12,
                bar_button_padding = 8,
                inactive_button_color = "rgba(" .. text_inactive .. "1a)",
                on_double_click = "hyprctl dispatch 'kirkshell.toggle_maximize()'",
            },
        },
    })

    -- Buttons are laid out from the right edge: close, maximize, minimize.
    -- A click focuses the window first, so they act on the active window.
    local function button(icon, color, glyph, action)
        hl.plugin.hyprbars.add_button({
            bg_color = color,
            fg_color = "rgb(" .. glyph .. ")",
            size = 16,
            icon = icon,
            action = "hyprctl dispatch '" .. action .. "'",
        })
    end
    button("✕", "rgb(" .. close .. ")", close_glyph, "kirkshell.close()")
    button("□", "rgba(" .. text .. "1a)", text, "kirkshell.toggle_maximize()")
    button("−", "rgba(" .. text .. "1a)", text, "kirkshell.minimize()")

    -- Windows in the background: dimmer title bar, like Breeze.
    hl.window_rule({
        name = "kirkshell-title-inactive",
        match = { focus = false },
        ["hyprbars:bar_color"] = "rgb(" .. bar_inactive .. ")",
        ["hyprbars:title_color"] = "rgb(" .. text_inactive .. ")",
    })

    if plugin_fn("title_bars") then
        hl.window_rule({ name = "kirkshell-no-title-bar", match = { tag = NO_TITLE_TAG }, ["hyprbars:no_bar"] = true })
        by_plugin = tell_plugin()
    end
    if not by_plugin then
        -- Without the plugin (not built for this Hyprland yet), every app gets
        -- one but the helper windows, picture in picture and the apps given
        -- none in Kirkshell Settings.
        local classes = {}
        for _, list in ipairs({ helper_classes, kde.setting_list("noTitleBar") }) do
            for _, class in ipairs(list) do
                class = class:lower()
                if class ~= "" and not fallback_none[class] then
                    fallback_none[class] = true
                    table.insert(classes, regex_escape(class))
                end
            end
        end
        hl.window_rule({
            name = "kirkshell-no-title-classes",
            match = { class = "(?i)^(" .. table.concat(classes, "|") .. ")$" },
            ["hyprbars:no_bar"] = true,
        })
        local titles = {}
        for _, title in ipairs(helper_titles) do table.insert(titles, regex_escape(title)) end
        hl.window_rule({
            name = "kirkshell-no-title-pip",
            match = { title = "^(" .. table.concat(titles, "|") .. ")$" },
            ["hyprbars:no_bar"] = true,
        })
    end

    K.frame.top = border + height
    K.title_bar_height = height
end

-- Does this window have Kirkshell's title bar?
function K.has_title_bar(win)
    if not K.title_bar_height or not win then return false end
    if by_plugin then
        for _, t in ipairs(win.tags or {}) do
            if t == NO_TITLE_TAG then return false end
        end
        return true
    end
    -- (the rules without the plugin, but not ones from kirkshell.no_title_bar())
    local title = win.title or ""
    for _, t in ipairs(helper_titles) do
        if title == t then return false end
    end
    return not fallback_none[(win.class or ""):lower()]
end

-- How far this window's frame reaches past its contents (title bar, border),
-- and how round its corners are
function K.frame_of(win)
    local fs = win and win.fullscreen or 0
    if fs & 2 ~= 0 then return { top = 0, side = 0, radius = 0 } end
    local edge_to_edge = K.is_maximized(win) and not K.floating_maximized
    local side = edge_to_edge and 0 or border
    local top = side + (K.has_title_bar(win) and K.title_bar_height or 0)
    return { top = top, side = side, radius = edge_to_edge and 0 or (K.rounding or 0) }
end

-- No title bar for windows matching a class pattern, for your own
-- hyprland.lua: kirkshell.no_title_bar("^(com\\.example\\..*)$")
function K.no_title_bar(class_pattern)
    if hl.plugin.hyprbars == nil or type(class_pattern) ~= "string" then return end
    table.insert(user_patterns, class_pattern)
    if by_plugin then
        tell_plugin()
        return
    end
    K.no_title_count = (K.no_title_count or 0) + 1
    hl.window_rule({
        name = "kirkshell-user-no-title-" .. K.no_title_count,
        match = { class = class_pattern },
        ["hyprbars:no_bar"] = true,
    })
end


-- Placing windows ---------------------------------------------------------------

-- All of a monitor, in layout coordinates
local function screen_box(mon)
    local w, h = mon.width / mon.scale, mon.height / mon.scale
    if mon.transform % 2 == 1 then w, h = h, w end
    return { x = mon.x, y = mon.y, w = w, h = h }
end

-- The part of a monitor windows may use (without the panel), in layout
-- coordinates.
function K.work_area(mon)
    local s = screen_box(mon)
    local r = mon.reserved or {}
    local left, top, right, bottom = r.left or 0, r.top or 0, r.right or 0, r.bottom or 0
    return { x = s.x + left, y = s.y + top, w = s.w - left - right, h = s.h - top - bottom }
end

local function near_box(a, b, slack)
    return a and b and math.abs(a.x - b.x) <= slack and math.abs(a.y - b.y) <= slack
        and math.abs(a.w - b.w) <= slack and math.abs(a.h - b.h) <= slack
end

local function same_box(a, b)
    return near_box(a, b, 2)
end

-- The window's contents box now
local function box_of(win)
    return { x = win.at.x, y = win.at.y, w = win.size.x, h = win.size.y }
end

local function place(win, box)
    hl.dispatch(hl.dsp.window.resize({ x = math.floor(box.w), y = math.floor(box.h), window = win }))
    hl.dispatch(hl.dsp.window.move({ x = math.floor(box.x), y = math.floor(box.y), window = win }))
end

-- The frame round a window's contents: "side" all round (the border), and the
-- title bar on top if it has one
local function frame_for(win, side)
    return { side = side, top = side + (K.has_title_bar(win) and K.title_bar_height or 0) }
end

-- The window's contents box for a tile: the frame (title bar, border) must
-- fit inside the tile too, and so must the gap round maximized windows (half
-- of it between two tiles).
local function tile_box(area, h, v, f)
    local g = K.window_gap or 0
    area = { x = area.x + g, y = area.y + g, w = area.w - 2 * g, h = area.h - 2 * g }
    local x, w = area.x, area.w
    if h == "left" then
        w = area.w / 2 - g / 2
    elseif h == "right" then
        x, w = area.x + area.w / 2 + g / 2, area.w / 2 - g / 2
    end
    local y, ht = area.y, area.h
    if v == "top" then
        ht = area.h / 2 - g / 2
    elseif v == "bottom" then
        y, ht = area.y + area.h / 2 + g / 2, area.h / 2 - g / 2
    end
    f = f or K.frame
    return { x = x + f.side, y = y + f.top, w = w - 2 * f.side, h = ht - f.top - f.side }
end

-- A contents box moved (and made smaller if need be) so the window, frame and
-- all, is inside the area. "lim" is the app's own limits, if they count: a
-- window that can't get that small starts at the area's top left.
local function fit(box, area, f, lim)
    local w = math.max(1, lim and lim.min_w or 1, math.min(box.w, area.w - 2 * f.side))
    local h = math.max(1, lim and lim.min_h or 1, math.min(box.h, area.h - f.top - f.side))
    local x = math.max(area.x + f.side, math.min(box.x, area.x + area.w - f.side - w))
    local y = math.max(area.y + f.top, math.min(box.y, area.y + area.h - f.side - h))
    return { x = x, y = y, w = w, h = h }
end

-- Maximize --------------------------------------------------------------------
-- Kirkshell maximizes floating windows itself: a maximized window gets all of
-- the screen but the panel (and the gap round maximized windows), and stays
-- an ordinary window, so a click on a window behind it brings that one to the
-- front. (Hyprland's own maximize keeps a maximized window under the others,
-- yet lets it take the clicks meant for them.) Tiled windows use Hyprland's.
--
-- A maximized window has the tag "kirkshell-maximized", and a record in the
-- tag "kirkshell-maximized:DX,DY,W,H,MX,MY,MW,MH": where it was before (DX,DY
-- from the top left of the work area) and its size (W,H), and the box it was
-- given (MX,MY from the top left of its screen; MW,MH). Tags last through a
-- reload of these settings. The kirkshell-minimize plugin
-- (plugins/minimize/main.cpp) passes apps' own maximize requests on to
-- kirkshell.app_maximize(), tells apps whether they are maximized, and
-- brings a maximized window back to its own size when it is dragged.

local MAXIMIZED = "kirkshell-maximized"
local RECORD = MAXIMIZED .. ":"
local RECORD_PATTERN = "^kirkshell%-maximized:" .. ("(%-?%d+)"):rep(8, ",") .. "$"

local function int(v) return math.floor(v + 0.5) end

local function has_tag(win, name)
    for _, t in ipairs(win and win.tags or {}) do
        if t == name then return true end
    end
    return false
end

local function is_tagged(win) return has_tag(win, MAXIMIZED) end

-- Is the window maximized (by Kirkshell, or by Hyprland if it is tiled)?
function K.is_maximized(win)
    return win ~= nil and ((win.fullscreen or 0) == 1 or is_tagged(win))
end

-- The window's record (see above) as numbers, and the tag it is in
local function record_of(win)
    for _, t in ipairs(win.tags or {}) do
        if t:sub(1, #RECORD) == RECORD then
            local n = { t:match(RECORD_PATTERN) }
            if #n ~= 8 then return nil, t end
            for i = 1, 8 do n[i] = tonumber(n[i]) end
            return { dx = n[1], dy = n[2], w = n[3], h = n[4], mx = n[5], my = n[6], mw = n[7], mh = n[8] }, t
        end
    end
    return nil, nil
end

local function tag(win, t)
    hl.dispatch(hl.dsp.window.tag({ tag = t, window = win }))
end

local function write_record(win, rec, box, mon)
    local _, old = record_of(win)
    local new = string.format("%s%d,%d,%d,%d,%d,%d,%d,%d", RECORD, int(rec.dx), int(rec.dy), int(rec.w), int(rec.h),
        int(box.x - mon.x), int(box.y - mon.y), int(box.w), int(box.h))
    if new == old then return end
    if old then tag(win, "-" .. old) end
    tag(win, "+" .. new)
end

-- Apps are told whether they are maximized: their own maximize button shows
-- it, and they keep it, or the size of their window, for the next time. (The
-- plugin tells those that leave room for a shadow that they always are: see
-- plugins/minimize/main.cpp and "Sizes" below.)
local function tell_app(win, on)
    local set = plugin_fn("set_maximized")
    if set then pcall(set, win.address, on) end
end

-- (so the panel's menu says "Maximize" or "Restore Size")
local function announce(win, on)
    hl.dispatch(hl.dsp.event(string.format("kirkshell-maximized,%s,%d", win.address, on and 1 or 0)))
end

-- Not maximized any more (left where it is)
local function unmark(win)
    local _, old = record_of(win)
    if is_tagged(win) then tag(win, "-" .. MAXIMIZED) end
    if old then tag(win, "-" .. old) end
    tell_app(win, false)
    announce(win, false)
end

-- The smallest and biggest the app lets its window be (known with the plugin)
local function size_limits(win)
    local get = plugin_fn("size_limits")
    if not get then return nil end
    local ok, min_w, min_h, max_w, max_h = pcall(get, win.address)
    if not ok or type(min_w) ~= "number" then return nil end
    local function most(v) return (type(v) == "number" and v > 0) and v or math.huge end
    return { min_w = min_w, min_h = tonumber(min_h) or 0, max_w = most(max_w), max_h = most(max_h) }
end

-- The contents box a maximized window gets on a monitor: all of the work area
-- but the gap round it and the window's frame (no border when maximized
-- windows go edge to edge), or as much as the app lets it have.
local function maximized_box(win, mon)
    local box = tile_box(K.work_area(mon), nil, nil, frame_for(win, K.floating_maximized and border or 0))
    local lim = size_limits(win)
    if lim then
        -- (smaller: in the middle; bigger than the screen: from the top left)
        local w = math.max(lim.min_w, math.min(box.w, lim.max_w))
        local h = math.max(lim.min_h, math.min(box.h, lim.max_h))
        box = { x = box.x + math.max(0, (box.w - w) / 2), y = box.y + math.max(0, (box.h - h) / 2), w = w, h = h }
    end
    return { x = math.floor(box.x), y = math.floor(box.y), w = math.floor(box.w), h = math.floor(box.h) }
end

-- Where a maximized window goes back to: where it was on the screen it is on
-- now (made to fit if that screen is smaller)
local function unmaximized_box(win, mon)
    local rec = record_of(win)
    if not rec then return nil end
    local area = K.work_area(mon)
    return fit({ x = area.x + rec.dx, y = area.y + rec.dy, w = rec.w, h = rec.h }, area, frame_for(win, border))
end

-- Is a box (nearly) as big as the window would be maximized? Apps don't
-- always take exactly the size they are given, and some open that big.
local FULL_SLACK = 32
local function is_full(box, win, mon)
    -- (the whole screen, whatever size the app allows: a window that can't
    -- get that big is never full)
    local max = tile_box(K.work_area(mon), nil, nil, frame_for(win, K.floating_maximized and border or 0))
    return box ~= nil and box.w >= max.w - FULL_SLACK and box.h >= max.h - FULL_SLACK
end

-- Does the window fill its screen as if maximized, marked or not?
local function fills(win)
    local mon = win.monitor or hl.get_active_monitor()
    return mon ~= nil and win.floating and (win.fullscreen or 0) == 0 and is_full(box_of(win), win, mon)
end

-- Is a box too small to be the size of an app's window?
local function is_tiny(box) return box.w < 400 and box.h < 300 end

-- Where a window that has no smaller size to go back to goes: two thirds of
-- the screen, in the middle
local function middle_box(win, mon)
    local area = K.work_area(mon)
    local w, h = area.w * 2 / 3, area.h * 2 / 3
    local lim = size_limits(win)
    if lim then w, h = math.max(w, lim.min_w), math.max(h, lim.min_h) end
    local box = { x = area.x + (area.w - w) / 2, y = area.y + (area.h - h) / 2, w = w, h = h }
    box = fit(box, area, frame_for(win, border))
    return { x = math.floor(box.x), y = math.floor(box.y), w = math.floor(box.w), h = math.floor(box.h) }
end

-- "opening": the app asked for it as it opened
local function maximize(win, opening)
    local mon = win.monitor or hl.get_active_monitor()
    if not mon then return end
    local now = box_of(win)
    -- (nothing for a window the app won't let get any bigger)
    local lim = size_limits(win)
    if lim and lim.max_w <= now.w + 2 and lim.max_h <= now.h + 2 then return end
    local box = maximized_box(win, mon)
    local area = K.work_area(mon)
    -- (a window that was as big already comes back to the middle of the
    -- screen, also when it is dragged; so does one that never had a size: an
    -- app that has only been maximized so far may open tiny)
    local from = (is_full(now, win, mon) or (opening and is_tiny(now))) and middle_box(win, mon) or now
    if not is_tagged(win) then tag(win, "+" .. MAXIMIZED) end
    write_record(win, { dx = from.x - area.x, dy = from.y - area.y, w = from.w, h = from.h }, box, mon)
    place(win, box)
    tell_app(win, true)
    announce(win, true)
end

local function restore(win)
    local mon = win.monitor or hl.get_active_monitor()
    local box = mon and unmaximized_box(win, mon)
    -- (no smaller size known, or that one is as big: the middle of the screen)
    if mon and (is_full(box, win, mon) or (not box and fills(win))) then box = middle_box(win, mon) end
    unmark(win)
    if box then place(win, box) end
end

-- Sizes -------------------------------------------------------------------------
-- An app that always hears it is maximized (Chrome, Firefox: see
-- plugins/minimize/main.cpp) can't tell how big its window is. All it keeps
-- as it closes is that it was maximized, and the next time it asks for that
-- before its window is open. So Kirkshell keeps the size for it, and whether
-- it was maximized, by the app's class, and gives it to the windows that ask
-- (they get the tag "kirkshell-reopened"). An app's smaller extra windows
-- don't ask, so they stay as they are; one of them counts only as long as
-- no window that asked was closed. Picture in picture never counts (it is
-- pinned, see rules.lua).

local REOPENED = "kirkshell-reopened"
local sizes_file = state_home .. "/kirkshell/window-sizes.json"
local sizes -- class -> { w, h, maximized, reopened }, once read

local function kept_size(class)
    if not sizes then
        local t = json.read(sizes_file)
        sizes = type(t) == "table" and t or {}
    end
    local s = sizes[class]
    if type(s) ~= "table" or type(s.w) ~= "number" or type(s.h) ~= "number" or s.w < 1 or s.h < 1 then return nil end
    return s
end

-- How big a window is (before it was maximized), and whether it is maximized
local function size_of(win)
    if not win.floating or (win.fullscreen or 0) ~= 0 then return nil end
    local on = is_tagged(win)
    local rec = on and record_of(win)
    return { w = int(rec and rec.w or win.size.x), h = int(rec and rec.h or win.size.y), maximized = on }
end

-- A window closes: keep its size if the app can't
local function keep_size(win)
    local leaves_room = plugin_fn("leaves_room")
    local class = win.class or ""
    if not leaves_room or win.xwayland or win.pinned or class == "" then return end
    local ok, yes = pcall(leaves_room, win.address)
    if not ok or yes ~= true then return end
    local was, now = kept_size(class), size_of(win)
    if not now then return end
    now.reopened = has_tag(win, REOPENED)
    if was and was.reopened and not now.reopened then return end
    if was and was.w == now.w and was.h == now.h and was.maximized == now.maximized and was.reopened == now.reopened then return end
    sizes[class] = now
    json.write(sizes_file, sizes)
end

-- The size of the app's window that was used last, if it has another open
local function open_size(win)
    local ok, list = pcall(hl.get_windows)
    local best, best_rank
    for _, other in ipairs(ok and list or {}) do
        if other.address ~= win.address and other.class == win.class and not other.xwayland and not other.pinned then
            local id = other.focus_history_id or -1
            local rank = (has_tag(other, REOPENED) and 0 or 1e6) + (id >= 0 and id or 1e5)
            if not best or rank < best_rank then best, best_rank = other, rank end
        end
    end
    return best and size_of(best)
end

-- A window opens whose app was open before: as big as it was, round the same
-- middle. (Not known yet: at least not small, as Firefox is then.)
local function reopen(win)
    local mon = win.monitor
    if not win.floating or (win.fullscreen or 0) ~= 0 or not mon then return end
    tag(win, "+" .. REOPENED)
    local now, area, g = box_of(win), K.work_area(mon), K.window_gap
    local size = open_size(win) or kept_size(win.class or "")
    if not size then
        if now.w >= area.w / 2 or now.h >= area.h / 2 then return end
        size = { w = area.w * 2 / 3, h = area.h * 2 / 3 }
    end
    if is_tagged(win) then unmark(win) end -- (it was as big as the screen as it opened)
    area = { x = area.x + g, y = area.y + g, w = area.w - 2 * g, h = area.h - 2 * g }
    place(win, fit({ x = now.x + (now.w - size.w) / 2, y = now.y + (now.h - size.h) / 2, w = size.w, h = size.h },
        area, frame_for(win, border), size_limits(win)))
    if size.maximized or fills(win) then maximize(win) end
end

-- Some apps ask to be maximized again right after they leave full screen (as
-- Hyprland tells them they are maximized). That is no click on their
-- maximize button, so for a moment it is ignored, as Hyprland does for tiled
-- windows.
local echoes = {} -- address -> while that may still come
local function expect_echo(address)
    local token = {}
    echoes[address] = token
    hl.timer(function()
        if echoes[address] == token then echoes[address] = nil end
    end, { timeout = 1500, type = "oneshot" })
end

local function take_echo(address)
    if echoes[address] == nil then return false end
    echoes[address] = nil
    return true
end

-- A floating window maximized by Hyprland: maximized by Kirkshell instead.
-- "click": Hyprland just did it for an app's own maximize button (when the
-- plugin doesn't pass the click on) or a key of your own. That works both
-- ways: a window that was maximized, or filled the screen, gets smaller.
-- Otherwise (from before Kirkshell did it, or a window that was tiled) it
-- just stays maximized.
local function convert(address, click)
    local win = K.window_by_address(address)
    if not win or not win.floating or (win.fullscreen or 0) ~= 1 then return end
    hl.dispatch(hl.dsp.window.fullscreen({ window = win, mode = "maximized", action = "unset" }))
    if (win.fullscreen or 0) ~= 0 or take_echo(win.address) then return end
    -- (Hyprland has put it back at its size from before, in the middle)
    if is_tagged(win) or (click and fills(win)) then restore(win) else maximize(win) end
end

local function convert_soon(address, click)
    -- (once Hyprland is done with what it is doing)
    hl.timer(function() convert(address, click) end, { timeout = 1, type = "oneshot" })
end

-- The maximize button on title bars, a double click on them, Meta+F,
-- Meta+PageUp and the panel's menu: maximize the window, or put it back as
-- it was
function K.toggle_maximize(address)
    local win = K.window_by_address(address)
    if not win then return noop() end
    if not win.floating then
        hl.dispatch(hl.dsp.window.fullscreen({ window = win, mode = "maximized", action = "toggle" }))
        return noop()
    end
    local fs = win.fullscreen or 0
    if fs ~= 0 then
        -- out of full screen (or Hyprland's maximize) first
        hl.dispatch(hl.dsp.window.fullscreen({ window = win, mode = fs == 2 and "fullscreen" or "maximized", action = "unset" }))
        if (win.fullscreen or 0) ~= 0 then return noop() end
        if fs == 1 and not is_tagged(win) then return noop() end
    end
    if is_tagged(win) or fills(win) then restore(win) else maximize(win) end
    return noop()
end

-- An app asked to be maximized (want = true), or not any more (false): passed
-- on by the kirkshell-minimize plugin. An app that always hears it is
-- maximized always asks for the second, which only means its maximize button
-- was clicked: nil. "initial": it asked before its window was open (which
-- from such an app only means that it was open before: nil too).
function K.app_maximize(address, want, initial)
    local win = K.window_by_address(address)
    if not win or (win.fullscreen or 0) == 2 then return noop() end
    if initial and want == nil then
        reopen(win)
        return noop()
    end
    if want ~= false and take_echo(win.address) then return noop() end
    -- (a window that fills the screen counts as maximized, marked or not:
    -- its button then makes it smaller)
    local on = K.is_maximized(win) or fills(win)
    if want == nil then want = not on end
    if want == on then
        if want and win.floating and not K.is_maximized(win) then
            -- an app asking to be maximized while it fills the screen
            -- already: maximized properly, so it shows its restore button
            maximize(win)
        else
            tell_app(win, on) -- (it has it wrong: tell it again)
        end
        return noop()
    end
    if not win.floating then
        -- Hyprland's maximize, but not as a tiled window opens (it would
        -- cover the others)
        if not initial then
            hl.dispatch(hl.dsp.window.fullscreen({ window = win, mode = "maximized", action = "toggle" }))
        end
        return noop()
    end
    if (win.fullscreen or 0) == 1 then
        hl.dispatch(hl.dsp.window.fullscreen({ window = win, mode = "maximized", action = "unset" }))
        if (win.fullscreen or 0) ~= 0 or not is_tagged(win) then return noop() end
    end
    if want then maximize(win, initial) else restore(win) end
    return noop()
end

-- A maximized window made to fit its screen as it is now
local function refit(win)
    local rec = record_of(win)
    local mon = win.monitor
    if not rec or not mon then return end
    local now = box_of(win)
    local given = { x = mon.x + rec.mx, y = mon.y + rec.my, w = rec.mw, h = rec.mh }
    -- (an app may not take exactly the size it was given)
    if not near_box(now, given, FULL_SLACK) then
        -- moved or resized since (by the app, or dragged without the plugin):
        -- an ordinary window again, where it is
        unmark(win)
        return
    end
    local box = maximized_box(win, mon)
    -- (also when it was moved a little: Hyprland puts a window that leaves
    -- full screen in the middle of the screen)
    if same_box(given, box) and math.abs(now.x - box.x) <= 2 and math.abs(now.y - box.y) <= 2 then return end
    write_record(win, rec, box, mon)
    place(win, box)
end

-- Maximized windows keep filling their screen when a screen is plugged in,
-- taken out or changed, the panel changes size, or a window goes to another
-- screen. (The panel calls this when its size changes.)
function K.refit_maximized()
    local ok, list = pcall(hl.get_windows)
    for _, win in ipairs(ok and list or {}) do
        local fs = win.fullscreen or 0
        if not win.floating then
            if is_tagged(win) then unmark(win) end -- (tiled since)
        elseif fs == 1 then
            convert(win.address)
        elseif fs == 0 and is_tagged(win) and not (win.workspace and win.workspace.special) then
            refit(win)
        end
    end
    return noop()
end

-- Is Hyprland running (it has screens), not just checking these settings?
-- (`Hyprland --verify-config` crashes on the way out if a timer was made.)
local function running()
    local ok, list = pcall(hl.get_monitors)
    return ok and type(list) == "table" and #list > 0
end

local refit_pending = false
local function refit_soon()
    if refit_pending or not running() then return end
    refit_pending = true
    hl.timer(function()
        refit_pending = false
        K.refit_maximized()
    end, { timeout = 150, type = "oneshot" })
end

for _, event in ipairs({ "monitor.added", "monitor.removed", "monitor.layout_changed", "layer.opened", "layer.closed",
    "workspace.move_to_monitor", "window.move_to_workspace", "config.reloaded" }) do
    hl.on(event, refit_soon)
end

-- Is it a window Hyprland places and sizes (not an X11 menu, tooltip or
-- overlay, which place themselves)? Wayland windows always are; for X11
-- ones only the plugin can tell.
local function managed(win)
    if not win.xwayland then return true end
    local check = plugin_fn("managed")
    if not check then return false end
    local ok, yes = pcall(check, win.address)
    return ok and yes == true
end

-- Does the window cover all of its screen, the panel too (as a game may
-- that makes itself as big as the screen instead of going full screen)?
local function covers_screen(win, mon)
    local s, b = screen_box(mon), box_of(win)
    return b.x <= s.x and b.y <= s.y and b.x + b.w >= s.x + s.w and b.y + b.h >= s.y + s.h
end

-- An ordinary window, which may be given another size and place? Not one that
-- covers the panel too, a menu, or a minimized window.
local function ordinary(win)
    if not win.floating or (win.fullscreen or 0) ~= 0 or is_tagged(win) or not win.monitor then return false end
    if (win.workspace and win.workspace.special) or not managed(win) then return false end
    return not covers_screen(win, win.monitor)
end

-- A window that opens as big as the screen opens maximized: inside the gap
-- round maximized windows, its own button shows it is maximized (X11 apps'
-- too), and that button or a drag makes it smaller.
local function maximize_if_full(win)
    if ordinary(win) and fills(win) then maximize(win) end
end

-- A window that opens wider or taller than the free part of the screen is
-- made to fit in it (inside that same gap). Chrome's first window is nearly
-- as tall as the whole screen, and Hyprland puts one that doesn't fit with
-- its title bar, buttons and all, above the top of the screen. It also
-- forgets the title bar as it puts a window in the middle: one that is almost
-- as tall as the screen (Kirkshell Settings on a MacBook's) is moved down.
local function keep_on_screen(win)
    if not ordinary(win) then return end
    local area, f, now = K.work_area(win.monitor), frame_for(win, border), box_of(win)
    local fits = now.w + 2 * f.side <= area.w and now.h + f.top + f.side <= area.h
    if fits and (now.y - f.top >= area.y or not K.has_title_bar(win)) then return end
    local g = K.window_gap
    area = { x = area.x + g, y = area.y + g, w = area.w - 2 * g, h = area.h - 2 * g }
    place(win, fit(now, area, f, size_limits(win)))
end

local fs_was = {} -- address -> the window's full screen state, as last seen
local opened = {} -- address -> true once the window is open (not still opening)
if running() then -- (the settings were reloaded: windows are open)
    local ok, list = pcall(hl.get_windows)
    -- with the plugin, Hyprland leaves apps' maximize requests to Kirkshell
    -- (the window rules above), also for the windows already open, which
    -- the rules don't reach
    local take = plugin_fn("take_maximize_requests")
    for _, win in ipairs(ok and list or {}) do
        fs_was[win.address] = win.fullscreen or 0
        opened[win.address] = true
        if take then pcall(take, win.address) end
        -- (windows from before the plugin was loaded: apps are told again,
        -- and those as big as the screen are maximized as if new)
        if is_tagged(win) then tell_app(win, true) else maximize_if_full(win) end
    end
end

hl.on("window.fullscreen", function(win)
    if not win then return end
    local address = win.address
    local fs = win.fullscreen or 0
    local was = fs_was[address] or 0
    fs_was[address] = fs
    if was == 2 and fs ~= 2 then expect_echo(address) end
    if not win.floating then
        tell_app(win, fs == 1)
    elseif fs == 1 then
        -- (an app asking as it opens is no click)
        convert_soon(address, opened[address] == true)
    elseif fs == 0 and was ~= 0 and is_tagged(win) then
        refit_soon() -- (back from full screen: the screen may have changed)
    end
end)

hl.on("window.open", function(win)
    if not win then return end
    opened[win.address] = true
    maximize_if_full(win)
    keep_on_screen(win)
end)

hl.on("window.update_state", function(win, changes)
    if not win or type(changes) ~= "table" then return end
    if changes.float == false and is_tagged(win) then
        unmark(win) -- tiled now
    elseif changes.float == true and (win.fullscreen or 0) == 1 then
        convert_soon(win.address)
    end
end)

-- Quick tiling ----------------------------------------------------------------
-- Meta+Left/Right: left or right half. Meta+Up/Down: top or bottom half.
-- Combine them for a quarter (Meta+Left then Meta+Up: top left). The
-- opposite key goes back one step, and back to where the window was.

local tiles = {}

function K.quick_tile(dir)
    local win = hl.get_active_window()
    if not win then return noop() end
    if not win.floating then
        -- a tiled window: swap it with its neighbor, as before
        hl.dispatch(hl.dsp.window.move({ direction = dir }))
        return noop()
    end
    local mon = win.monitor or hl.get_active_monitor()
    if not mon then return noop() end
    local fs = win.fullscreen or 0
    if fs == 2 then return noop() end -- (not while it is full screen)
    if fs == 1 then
        hl.dispatch(hl.dsp.window.fullscreen({ window = win, mode = "maximized", action = "unset" }))
    end

    local now = box_of(win)
    if is_tagged(win) then
        -- maximized: tiled from (and back to) where it was before
        now = unmaximized_box(win, mon) or now
        unmark(win)
    end
    local t = tiles[win.address]
    -- moved or resized by hand since: start over from where it is now
    if t and not same_box(t.box, now) then t = nil end
    t = t or { restore = now }

    -- the opposite direction undoes a half, the same one sets it
    local opposite = { left = "right", right = "left", top = "bottom", bottom = "top" }
    local function step(current, want)
        if current == opposite[want] then return nil end
        return want
    end
    if dir == "left" or dir == "right" then
        t.h = step(t.h, dir)
    elseif dir == "up" then
        t.v = step(t.v, "top")
    elseif dir == "down" then
        t.v = step(t.v, "bottom")
    end

    if t.h == nil and t.v == nil then
        tiles[win.address] = nil
        place(win, t.restore)
        return noop()
    end
    -- (a window without a title bar goes right up to the top of its tile)
    t.box = tile_box(K.work_area(mon), t.h, t.v, frame_for(win, K.frame.side))
    tiles[win.address] = t
    place(win, t.box)
    return noop()
end

hl.on("window.close", function(win)
    if not win then return end
    keep_size(win)
    tiles[win.address] = nil
    fs_was[win.address] = nil
    opened[win.address] = nil
    echoes[win.address] = nil
end)

-- (windows still open as Hyprland ends: the log out screen closes them first)
hl.on("hyprland.shutdown", function()
    local ok, list = pcall(hl.get_windows)
    for _, win in ipairs(ok and list or {}) do keep_size(win) end
end)
