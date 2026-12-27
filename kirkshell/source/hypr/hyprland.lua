-- Kirkshell: a desktop built on Hyprland and Quickshell.
--
-- This file is replaced when Kirkshell updates. Put your own settings in
-- ~/.config/kirkshell/hyprland.lua instead: it is loaded last, so anything
-- in it wins. Hyprland's documentation: https://wiki.hypr.land/Configuring/

kirkshell = {}

-- Screens: use each one's best mode and let Hyprland pick the scale.
hl.monitor({
    output = "",
    mode = "preferred",
    position = "auto",
    scale = "auto",
})

hl.config({
    ecosystem = {
        no_update_news = true,
        no_donation_nag = true,
    },
    misc = {
        allow_session_lock_restore = true,
    },
    dwindle = {
        preserve_split = true,
        force_split = 2,
    },
})

require("kirkshell.session")
require("kirkshell.look")
require("kirkshell.input")
require("kirkshell.windows")
require("kirkshell.overview")
require("kirkshell.displays")
require("kirkshell.binds")
require("kirkshell.rules")

-- Your own settings
local home = os.getenv("HOME") or ""
local config_home = os.getenv("XDG_CONFIG_HOME")
if not config_home or config_home == "" then config_home = home .. "/.config" end
local user_file = config_home .. "/kirkshell/hyprland.lua"
local f = io.open(user_file, "r")
if f then
    f:close()
    require((user_file:gsub("%.lua$", "")))
end

-- Screens as set in Kirkshell Settings, and the lid (see kirkshell/displays.lua)
kirkshell.apply_displays()
