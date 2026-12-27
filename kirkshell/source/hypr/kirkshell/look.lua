-- Window look: Kirkus colors, rounded corners, soft deep shadows, calm
-- animations.

local kde = require("kirkshell.kde")
local c = kde.colors()

-- A thin outline round each window, and rounded corners (windows.lua needs
-- them too). The outline is a faint line, or the accent color with
-- "Outline windows in the accent color" (Kirkshell Settings > Windows).
kirkshell.border_size = 1
kirkshell.rounding = 12
local accent_border = kde.setting_bool("accentBorder", false)
local active_border = accent_border and "rgb(" .. c.accent .. ")" or "rgba(" .. c.text .. "2e)"
local inactive_border = accent_border and "rgba(" .. c.muted .. "33)" or "rgba(" .. c.text .. "17)"

-- Blur behind the panel, pop-ups and notifications (rules.lua says which);
-- none with Reduce transparency (Kirkshell Settings > Appearance), which
-- makes them solid. It is the one part of the look that costs the graphics
-- chip much.
local blur = not kde.setting_bool("reduceTransparency", false)

hl.config({
    general = {
        gaps_in = 4,
        gaps_out = 8,
        border_size = kirkshell.border_size,
        col = {
            active_border = active_border,
            inactive_border = inactive_border,
        },
        layout = "dwindle",
        resize_on_border = true,
        extend_border_grab_area = 10,
        hover_icon_on_border = true,
        snap = {
            enabled = true,
            window_gap = 10,
            monitor_gap = 10,
        },
    },

    decoration = {
        rounding = kirkshell.rounding,
        rounding_power = 2,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        dim_modal = true,
        -- As if lit from above. The shadow is a little smaller than its window
        -- (scale), or the part below it that doesn't fade yet would show as a
        -- hard band. That is a part of the window's height, so a bigger offset
        -- shows one below small windows, such as an app's question. Fainter in
        -- light mode, where the wallpaper is light too.
        shadow = {
            enabled = true,
            range = 44,
            render_power = 3,
            scale = 0.97,
            offset = { 0, 5 },
            color = c.dark and "rgba(00000080)" or "rgba(00000048)",
            color_inactive = c.dark and "rgba(00000040)" or "rgba(00000028)",
        },
        blur = {
            enabled = blur,
            size = 8,
            passes = 2,
            new_optimizations = true,
            vibrancy = 0.15,
            -- in dark mode, half as bright: a white window behind a pop-up
            -- would make it too light for gray words (contrast.js counts on it)
            brightness = c.dark and 0.5 or 1.0,
            popups = false,
        },
    },

    group = {
        col = {
            border_active = active_border,
            border_inactive = inactive_border,
        },
        groupbar = {
            font_family = "Google Sans",
            font_size = 10,
            height = 18,
            gradients = true,
            rounding = 6,
            gradient_rounding = 6,
            text_color = "rgb(" .. c.accent_text .. ")",
            text_color_inactive = "rgb(" .. c.text .. ")",
            col = {
                active = "rgb(" .. c.selection .. ")",
                inactive = "rgb(" .. c.window .. ")",
            },
        },
    },

    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        background_color = "rgb(" .. c.view .. ")",
        font_family = "Google Sans",
    },

    animations = {
        enabled = true,
    },
})

-- Short, smooth animations in the spirit of Plasma's defaults.
hl.curve("kirkOut", { type = "bezier", points = { { 0.22, 1 }, { 0.36, 1 } } })
hl.curve("kirkInOut", { type = "bezier", points = { { 0.65, 0 }, { 0.35, 1 } } })
hl.curve("kirkLinear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })

hl.animation({ leaf = "global", enabled = true, speed = 4, bezier = "kirkOut" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.5, bezier = "kirkOut", style = "popin 90%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.8, bezier = "kirkLinear", style = "popin 90%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3, bezier = "kirkOut" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.5, bezier = "kirkOut" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.8, bezier = "kirkLinear" })
hl.animation({ leaf = "border", enabled = true, speed = 3, bezier = "kirkOut" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 2, bezier = "kirkOut", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1.5, bezier = "kirkLinear", style = "fade" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3.5, bezier = "kirkInOut", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 3, bezier = "kirkOut", style = "slidevert" })
