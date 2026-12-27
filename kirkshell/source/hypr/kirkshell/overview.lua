-- The window overview: swipe three or four fingers up to see all the
-- windows side by side (on each screen, the windows of its desktop), and
-- down to put them back. Meta+W opens and closes it too. The shell draws it
-- (quickshell/overview); this tells the shell how far the fingers have gone
-- and where the windows are.

local K = kirkshell
local noop = hl.dsp.no_op

local function send(what)
    hl.dispatch(hl.dsp.event("kirkshell-overview," .. what))
end

local function round(v)
    return math.floor((v or 0) + 0.5)
end

-- The windows on each screen's desktop, bottom to top, as
-- address:screen:x:y:width:height, separated by ";"
function K.overview_windows()
    local list = {}
    for i, win in ipairs(hl.get_windows() or {}) do
        local ws, mon = win.workspace, win.monitor
        local shown = mon and mon.active_workspace
        if win.mapped ~= false and not win.hidden and ws and shown and ws.id == shown.id
            and win.at and win.size and win.size.x > 0 and win.size.y > 0 then
            -- (Hyprland draws tiled windows first, then floating and pinned
            -- ones, and a full screen window over them all)
            local layer = (win.fullscreen or 0) >= 2 and 3 or win.pinned and 2 or win.floating and 1 or 0
            list[#list + 1] = { win = win, screen = mon.name, order = layer * 100000 + i }
        end
    end
    table.sort(list, function(a, b) return a.order < b.order end)
    local out = {}
    for _, e in ipairs(list) do
        local w = e.win
        out[#out + 1] = string.format("%s:%s:%d:%d:%d:%d", w.address, e.screen,
            round(w.at.x), round(w.at.y), round(w.size.x), round(w.size.y))
    end
    return table.concat(out, ";")
end

-- A swipe: where the windows are as it starts, then how far up (below 0)
-- or down the fingers have gone, in touchpad units, and when.
local moved = 0

local function swipe(direction)
    return {
        start = function()
            moved = 0
            send(direction .. "," .. K.overview_windows())
        end,
        update = function(e)
            moved = moved + ((e.delta and e.delta.y) or 0)
            send(string.format("move,%d,%d", round(moved), round(e.time_ms)))
        end,
        finish = function(e)
            send(string.format("end,%s,%d", e.cancelled and "cancel" or "done", round(e.time_ms)))
        end,
    }
end

for _, fingers in ipairs({ 3, 4 }) do
    hl.gesture({ fingers = fingers, direction = "up", action = swipe("up") })
    hl.gesture({ fingers = fingers, direction = "down", action = swipe("down") })
end

-- Open it, or close it if it is open (Meta+W)
function K.overview()
    send("toggle," .. K.overview_windows())
    return noop()
end
