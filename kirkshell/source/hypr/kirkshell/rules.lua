-- Window and panel rules.

-- Do not let the screen go blank while something plays fullscreen.
hl.window_rule({
    name = "kirkshell-idle-fullscreen",
    match = { class = ".*" },
    idle_inhibit = "fullscreen",
})

-- Dialogs float in the middle of the screen, like on Plasma.
hl.window_rule({
    name = "kirkshell-dialogs",
    match = { modal = true },
    float = true,
    center = true,
})

local floating = {
    "^(org\\.kde\\.kdialog|kdialog)$",
    "^(org\\.kde\\.kwalletd6|kwalletd6|org\\.kde\\.ksecretd|ksecretd)$",
    "^(org\\.kde\\.plasma\\.emojier)$",
    "^(org\\.kde\\.kdeconnect\\.handler|org\\.kde\\.kdeconnect\\.daemon)$",
    "^(org\\.kde\\.kcalc)$",
    "^(org\\.kde\\.bluedevilwizard|org\\.kde\\.bluedevilsendfile)$",
    "^(org\\.kde\\.secretprompter)$",
    "^(xdg-desktop-portal-kde|org\\.freedesktop\\.impl\\.portal\\.desktop\\.kde)$",
    "^(xdg-desktop-portal-gtk)$",
    "^(org\\.pulseaudio\\.pavucontrol|pavucontrol)$",
    "^(nm-connection-editor)$",
    "^(hyprland-share-picker|hyprland-dialog|hyprland-donate-screen)$",
}
for i, pattern in ipairs(floating) do
    hl.window_rule({
        name = "kirkshell-float-" .. i,
        match = { class = pattern },
        float = true,
        center = true,
    })
end

-- File copy progress and similar small Dolphin windows
hl.window_rule({
    name = "kirkshell-dolphin-progress",
    match = { class = "^(org\\.kde\\.dolphin)$", title = "^(Copying|Moving|Deleting|Progress Dialog|Creating).*" },
    float = true,
})

-- Picture-in-picture video stays on top in a corner.
hl.window_rule({
    name = "kirkshell-pip",
    match = { title = "^(Picture-in-Picture|Picture in picture)$" },
    float = true,
    pin = true,
    keep_aspect_ratio = true,
    size = { "30%", "30%" },
    move = { "68%", "64%" },
})

-- Fix some dragging issues with XWayland
hl.window_rule({
    name = "kirkshell-fix-xwayland-drags",
    match = {
        class = "^$",
        title = "^$",
        xwayland = true,
        float = true,
        fullscreen = false,
        pin = false,
    },
    no_focus = true,
})

-- The window holding older apps' tray icons: see-through and out of sight,
-- under the panel for a moment when one is clicked
hl.window_rule({
    name = "kirkshell-xembed-tray",
    match = { class = "^kirkshell-xembed-tray$" },
    no_blur = true,
    no_shadow = true,
    no_anim = true,
    no_focus = true,
    no_initial_focus = true,
})

-- The Kirkshell panel (and the window previews over it), popups, menus and
-- notifications: blur what is behind them.
for _, ns in ipairs({ "kirkshell-panel", "kirkshell-popup", "kirkshell-notifications", "kirkshell-osd", "kirkshell-launcher",
    "kirkshell-switcher", "kirkshell-menu", "kirkshell-dialog" }) do
    hl.layer_rule({
        name = "kirkshell-blur-" .. ns,
        match = { namespace = "^" .. ns .. "$" },
        blur = true,
        blur_popups = true,
        ignore_alpha = 0.4,
    })
end

hl.layer_rule({
    name = "kirkshell-wallpaper",
    match = { namespace = "^kirkshell-wallpaper$" },
    no_anim = true,
})

-- The minimize animation draws the window itself, so it has to show up and go
-- away at once, without a fade.
hl.layer_rule({
    name = "kirkshell-effects",
    match = { namespace = "^kirkshell-effects$" },
    no_anim = true,
})

-- So does the window overview: it starts and ends with the windows drawn
-- where they are.
hl.layer_rule({
    name = "kirkshell-overview",
    match = { namespace = "^kirkshell-overview$" },
    no_anim = true,
})

hl.layer_rule({
    name = "kirkshell-logout",
    match = { namespace = "^kirkshell-logout$" },
    blur = true,
    ignore_alpha = 0.1,
})

-- The admin password prompt
hl.layer_rule({
    name = "kirkshell-password",
    match = { namespace = "^kirkshell-password$" },
    blur = true,
    ignore_alpha = 0.1,
})
