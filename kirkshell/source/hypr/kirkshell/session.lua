-- Plasma-style window actions (minimize, show desktop, virtual desktops) and
-- session startup. The functions live in the global "kirkshell" table so the
-- panel can call them, e.g.  hyprctl dispatch 'kirkshell.show_desktop()'

local kde = require("kirkshell.kde")

kirkshell = kirkshell or {}
local K = kirkshell

-- Folder Kirkshell is installed in (this file is <dir>/hypr/kirkshell/session.lua)
local here = debug.getinfo(1, "S").source:gsub("^@", "")
K.dir = here:match("^(.*)/hypr/kirkshell/[^/]*$") or ((os.getenv("HOME") or "") .. "/.local/share/kirkshell")

-- Number of virtual desktops shown in the pager (settings.json "desktops").
-- One unless you choose more. Settings saved before that was the default
-- (settingsVersion below 2) with the old default of 4 mean one too; the
-- panel makes the same change in the file (quickshell/common/Settings.qml).
K.desktops = kde.setting_number("desktops", 1)
if kde.setting_number("settingsVersion", 0) < 2 and K.desktops == 4 then K.desktops = 1 end
K.desktops = math.max(1, math.min(20, K.desktops))

local MINIMIZED = "special:minimized"
local DESKTOP = "special:desktop"
local noop = hl.dsp.no_op

local function shell_quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function window_by_address(address)
    if address == nil then return hl.get_active_window() end
    address = tostring(address)
    if not address:match("^0x") then address = "0x" .. address end
    return hl.get_window("address:" .. address)
end
K.window_by_address = window_by_address

local function is_on(win, name)
    return win and win.workspace and win.workspace.name == name
end

local function current_workspace()
    local ws = hl.get_active_workspace()
    if ws and not ws.special then return ws.id end
    return 1
end

-- Minimize and restore animations ---------------------------------------------
-- The panel draws them: the window goes into its icon on the panel, and comes
-- back out of it. Kirkshell tells the panel first (an event with the window and
-- where it is on screen); the panel calls kirkshell.minimize_now() or
-- kirkshell.restore_now() once its picture of the window is showing, so the
-- window goes (or comes back) at the right moment. If the panel doesn't
-- answer, the window goes anyway.

local pending = {} -- address -> { token, timer }
local tokens = 0
local WAIT = { minimize = 800, restore = 1500 } -- ms

-- Is the panel there (to draw the animation, say)?
local function panel_running()
    local ok, layers = pcall(hl.get_layers, { namespace = "kirkshell-panel" })
    return ok and type(layers) == "table" and #layers > 0
end
K.panel_running = panel_running

local function cancel(address)
    local p = pending[address]
    pending[address] = nil
    if p and p.timer then p.timer:set_enabled(false) end
    return p
end

-- The window's own fade (and other animations) would show behind the panel's
-- animation: none for a moment
local function without_fade(win)
    hl.dispatch(hl.dsp.window.set_prop({ window = win, prop = "no_anim", value = "1" }))
    local address = win.address
    hl.timer(function()
        local w = window_by_address(address)
        if w then hl.dispatch(hl.dsp.window.set_prop({ window = w, prop = "no_anim", value = "unset" })) end
    end, { timeout = 300, type = "oneshot" })
end

-- Tell the panel; "kind" is minimize or restore, and "mon" the monitor the
-- window will be on (for restore)
local function announce(kind, win, mon)
    tokens = tokens + 1
    local token = tokens
    local f = K.frame_of and K.frame_of(win) or { top = 0, side = 0, radius = 0 }
    local x, y = win.at.x - f.side, win.at.y - f.top
    local from = win.monitor
    mon = mon or from
    if mon and from and mon.name ~= from.name then
        -- Hyprland keeps it at the same place on the other monitor
        x, y = x - from.x + mon.x, y - from.y + mon.y
    end
    local p = { token = token }
    pending[win.address] = p
    local address = win.address
    p.timer = hl.timer(function()
        if pending[address] ~= p then return end
        if kind == "minimize" then K.minimize_now(address) else K.restore_now(address) end
    end, { timeout = WAIT[kind], type = "oneshot" })
    hl.dispatch(hl.dsp.event(string.format("kirkshell-%s,%d,%s,%d,%d,%d,%d,%s,%d", kind, token, address,
        math.floor(x + 0.5), math.floor(y + 0.5), math.floor(win.size.x + 2 * f.side + 0.5),
        math.floor(win.size.y + f.top + f.side + 0.5), mon and mon.name or "", f.radius or 0)))
end

-- Is this (from the panel) the request being waited for? Not if a newer one is.
local function current(win, token)
    local p = pending[win.address]
    return not (p and token and p.token ~= tonumber(token))
end

-- Minimize: park the window on a hidden workspace; the panel shows it.
function K.minimize(address)
    local win = window_by_address(address)
    if not win or is_on(win, MINIMIZED) or pending[win.address] then return noop() end
    if panel_running() then
        announce("minimize", win)
        return noop()
    end
    return K.minimize_now(win.address)
end

-- (the panel's picture of the window is showing: "animated" true)
function K.minimize_now(address, token, animated)
    local win = window_by_address(address)
    if not win or not current(win, token) then return noop() end
    cancel(win.address)
    if is_on(win, MINIMIZED) then return noop() end
    if animated then without_fade(win) end
    hl.dispatch(hl.dsp.window.move({ window = win, workspace = MINIMIZED, follow = false }))
    return noop()
end

-- Bring a window back (from minimized or "show desktop") and focus it.
function K.activate(address)
    local win = window_by_address(address)
    -- (nothing while it is going or coming back)
    if not win or pending[win.address] then return noop() end
    if is_on(win, MINIMIZED) then
        if not panel_running() then return K.restore_now(win.address) end
        announce("restore", win, hl.get_active_monitor())
        return noop()
    end
    if is_on(win, DESKTOP) then
        hl.dispatch(hl.dsp.window.move({ window = win, workspace = current_workspace(), follow = false }))
    end
    hl.dispatch(hl.dsp.focus({ window = win }))
    if win.floating then
        hl.dispatch(hl.dsp.window.alter_zorder({ window = win, mode = "top" }))
    end
    return noop()
end

-- (the panel has drawn the window coming back: "animated" true)
function K.restore_now(address, token, animated)
    local win = window_by_address(address)
    if not win or not current(win, token) then return noop() end
    cancel(win.address)
    if animated then without_fade(win) end
    if is_on(win, MINIMIZED) or is_on(win, DESKTOP) then
        hl.dispatch(hl.dsp.window.move({ window = win, workspace = current_workspace(), follow = false }))
    end
    hl.dispatch(hl.dsp.focus({ window = win }))
    if win.floating then
        hl.dispatch(hl.dsp.window.alter_zorder({ window = win, mode = "top" }))
    end
    return noop()
end

-- A click on the app on the panel: focus it, or minimize it if it is
-- already focused.
function K.toggle(address)
    local win = window_by_address(address)
    if not win then return noop() end
    if pending[win.address] then return noop() end -- (still going or coming back)
    local active = hl.get_active_window()
    if active and active.address == win.address and not is_on(win, MINIMIZED) and not is_on(win, DESKTOP) then
        return K.minimize(address)
    end
    return K.activate(address)
end

-- (maximizing is in windows.lua: K.toggle_maximize)

function K.close(address)
    local win = window_by_address(address)
    if win then hl.dispatch(hl.dsp.window.close({ window = win })) end
    return noop()
end

function K.move_to_desktop(address, desktop)
    local win = window_by_address(address)
    if win then
        hl.dispatch(hl.dsp.window.move({ window = win, workspace = tonumber(desktop) or desktop, follow = false }))
    end
    return noop()
end

-- Apps asking to be minimized: from their own title-bar buttons (passed on
-- by the kirkshell-minimize plugin, as Hyprland drops these requests) or
-- from other taskbars. Asking to come back only restores a hidden window,
-- so an app can't use it to take focus.
hl.on("window.minimize", function(win, minimize)
    if not win then return end
    if minimize then
        K.minimize(win.address)
    elseif is_on(win, MINIMIZED) or is_on(win, DESKTOP) then
        K.activate(win.address)
    end
end)

-- Load that plugin, if it was built for the Hyprland that is running (one
-- built for another version would not load). `kirkshell titlebars` builds
-- it, with the title bars, into a file named after its source: after an
-- update Hyprland finds a new file here, and swaps the plugin it has loaded
-- for the new one as it reloads these settings.
do
    local state = os.getenv("XDG_STATE_HOME")
    if not state or state == "" then state = (os.getenv("HOME") or "") .. "/.local/state" end
    local dir = state .. "/kirkshell/plugins"
    local built_for, source
    local f = io.open(dir .. "/minimize.version", "r")
    if f then
        built_for = f:read("l")
        for line in f:lines() do source = line:match("^source (%x+)$") or source end
        f:close()
    end
    local function exists(path)
        local file = io.open(path, "r")
        if file then file:close() end
        return file ~= nil
    end
    -- (a build from before the files were named so: minimize.so)
    local path = source and dir .. "/minimize-" .. source .. ".so"
    if not (path and exists(path)) then path = dir .. "/minimize.so" end
    if built_for == hl.version() and exists(path) then
        hl.plugin.load(path)
    end
end

-- Show desktop (Meta+D): hide every window on this desktop, again to bring them
-- back. By desktop: the hidden windows' addresses, and which one was active.
local hidden = {}

-- Bring them back; tells whether there were any left to bring back (they may
-- have been closed, or opened from the panel)
local function unhide(ws)
    local list = hidden[ws]
    hidden[ws] = nil
    local found
    for _, address in ipairs(list) do
        local win = window_by_address(address)
        if win and is_on(win, DESKTOP) then
            hl.dispatch(hl.dsp.window.move({ window = win, workspace = ws, follow = false }))
            if not found or address == list.active then found = address end
        end
    end
    return found
end

function K.show_desktop()
    local ws = current_workspace()
    if hidden[ws] then
        local back = unhide(ws)
        if back then
            -- (the one that was active is again, unless you opened another)
            if not hl.get_active_window() then
                hl.dispatch(hl.dsp.focus({ window = window_by_address(back) }))
            end
            return noop()
        end
    end
    local active = hl.get_active_window()
    local list = { active = active and active.address }
    for _, win in ipairs(hl.get_windows({ workspace = ws })) do
        table.insert(list, win.address)
    end
    if #list == 0 then return noop() end
    hidden[ws] = list
    for _, address in ipairs(list) do
        hl.dispatch(hl.dsp.window.move({ window = window_by_address(address), workspace = DESKTOP, follow = false }))
    end
    return noop()
end

-- Leaving a desktop with hidden windows brings them back, like Plasma does.
hl.on("workspace.active", function(ws)
    for id in pairs(hidden) do
        if not ws or ws.id ~= id then unhide(id) end
    end
end)

-- Go to desktop N, or take the window there; nothing for a desktop you
-- don't have, as in Plasma.
function K.to_desktop(n, take_window)
    if n > K.desktops then return noop() end
    if take_window then
        hl.dispatch(hl.dsp.window.move({ workspace = n, follow = false }))
    else
        hl.dispatch(hl.dsp.focus({ workspace = n }))
    end
    return noop()
end

-- Next/previous virtual desktop, wrapping around like Plasma's pager.
function K.desktop_step(delta, take_window)
    local count = K.desktops
    local cur = current_workspace()
    for _, ws in ipairs(hl.get_workspaces()) do
        if not ws.special and ws.id and ws.id > count and ws.windows > 0 then count = math.max(count, ws.id) end
    end
    local target = ((cur - 1 + delta) % count) + 1
    if take_window then
        hl.dispatch(hl.dsp.window.move({ workspace = target, follow = true }))
    else
        hl.dispatch(hl.dsp.focus({ workspace = target }))
    end
    return noop()
end

-- Run a Kirkshell helper from bin/
function K.run(cmd)
    hl.exec_cmd(shell_quote(K.dir .. "/bin/kirkshell") .. " " .. cmd)
    return noop()
end

-- Start the rest of the desktop once Hyprland is up.
hl.on("hyprland.start", function()
    hl.exec_cmd(shell_quote(K.dir .. "/bin/kirkshell-session-start"))
end)
