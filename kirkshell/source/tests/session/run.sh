#!/bin/bash
# Runs Kirkshell in the real Hyprland without a graphics card (in a container,
# say): softgpu.cpp is a pretend one, drawn by the CPU. The session has a home
# folder of its own, so nothing of yours is changed, and it ends when the
# script given to it has run.
#   bash tests/session/run.sh SCRIPT
# In the script (bash), "app konsole" starts an app, "shot NAME" takes a
# picture of the screen (with grim), and hyprctl works as usual. For the mouse
# and keyboard, start wayvnc and use a VNC client. Not as root: Hyprland
# doesn't run then. What it can't show: how smooth anything is, real screens
# and touchpads, the lid.
#
#   SIZE=2880x1800 SCALE=2   the screen (1440x900 and 1, unless set)
#   SCREENS="DP-1 DP-2"      its name, or more of them (DP-1)
#   LIKE=FOLDER              a home folder where Kirkshell is installed, to look
#                            the same: with its settings, colors, icons and
#                            fonts (none: apps look plain, icons are missing)
#   PLUGINS=FOLDER           the title bars, made by "kirkshell titlebars build"
#                            (~/.local/state/kirkshell/plugins)
#   OUT=FOLDER               for the pictures and logs (/tmp/kirkshell-session);
#                            "frames" has a line for each time a screen was
#                            drawn: its name, how much of it (1 is all), where
#   NOSHELL=1                Hyprland only: no panel, no wallpaper

[ -f "${1:-}" ] || { sed -n '2,/^$/s/^# \{0,1\}//p' "$0" >&2; exit 2; }
[ "$(id -u)" != 0 ] || { echo "Hyprland doesn't run as root." >&2; exit 2; }
here=$(cd "$(dirname "$0")/../.." && pwd)
script=$(readlink -f "$1")

if [ -z "${KIRKSHELL_TEST_HOME:-}" ]; then
    # Around the session: the pretend card, and the home folder

    OUT=${OUT:-/tmp/kirkshell-session}
    OUT=$(mkdir -p "$OUT" && cd "$OUT" && pwd) || exit 1
    PLUGINS=${PLUGINS:-${XDG_STATE_HOME:-$HOME/.local/state}/kirkshell/plugins}

    # (the card is built once for the aquamarine installed)
    cache=${XDG_CACHE_HOME:-$HOME/.cache}/kirkshell
    source=$here/tests/session/softgpu.cpp
    card=$cache/softgpu-$(pkg-config --modversion aquamarine)-$(sha1sum <"$source" | cut -c1-12).so
    if [ ! -e "$card" ]; then
        mkdir -p "$cache"
        # shellcheck disable=SC2046  # (options, one word each)
        g++ -shared -fPIC -std=c++2b -O1 -Wall "$source" -o "$card.new" \
            $(pkg-config --cflags --libs aquamarine hyprutils pixman-1 libdrm egl glesv2) -ldl || exit 1
        mv -f "$card.new" "$card"
    fi

    # (a short name: Hyprland's sockets go in here, and their paths can't be long)
    tmp=$(mktemp -d /tmp/ks.XXXXXX)
    case $tmp in /tmp/ks.*) [ -d "$tmp" ] ;; *) false ;; esac || { echo "Could not make a temporary folder." >&2; exit 1; }
    trap 'rm -rf -- "$tmp"' EXIT

    export HOME=$tmp/home XDG_RUNTIME_DIR=$tmp/run KIRKSHELL_DIR=$here OUT card FRAMES_LOG=$OUT/frames
    unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
    unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS
    mkdir -m 700 "$HOME" "$XDG_RUNTIME_DIR"
    mkdir -p "$HOME/.config/kirkshell" "$HOME/.local/share" "$HOME/.local/state/kirkshell"
    if [ -d "$PLUGINS" ]; then
        ln -s "$PLUGINS" "$HOME/.local/state/kirkshell/plugins"
    else
        echo "(no title bars: there are none in $PLUGINS)"
    fi
    if [ -n "${LIKE:-}" ]; then
        ls "$LIKE/.config/kdeglobals" >/dev/null || exit 1
        for name in kdeglobals konsolerc katerc qt6ct gtk-3.0 gtk-4.0 kirkshell; do
            [ ! -e "$LIKE/.config/$name" ] || cp -aT "$LIKE/.config/$name" "$HOME/.config/$name"
        done
        # (copies of what the shell writes to as the colors change)
        mkdir "$HOME/.local/share/icons"
        for file in "$LIKE"/.local/share/{color-schemes,konsole,org.kde.syntax-highlighting,icons/Conflux-Kirkshell*}; do
            [ ! -e "$file" ] || cp -aT "$file" "$HOME${file#"$LIKE"}"
        done
        for file in "$LIKE"/.local/share/{fonts,wallpapers,icons/*}; do
            [ ! -e "$file" ] || [ -e "$HOME${file#"$LIKE"}" ] || ln -s "$file" "$HOME${file#"$LIKE"}"
        done
    fi
    printf '\nhl.monitor({ output = "", mode = "%s@60", position = "auto", scale = %s })\n' \
        "${SIZE:-1440x900}" "${SCALE:-1}" >>"$HOME/.config/kirkshell/hyprland.lua"

    # as in bin/kirkshell-start
    export XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=Hyprland XDG_MENU_PREFIX=kirkshell-
    export KDE_FULL_SESSION=true KDE_SESSION_VERSION=6 QT_QPA_PLATFORM="wayland;xcb" QT_QPA_PLATFORMTHEME=qt6ct
    export ELECTRON_OZONE_PLATFORM_HINT=auto MOZ_ENABLE_WAYLAND=1 XCURSOR_THEME=breeze_cursors XCURSOR_SIZE=24
    # no card, no seat, no systemd, and apps that draw without a card
    export HYPRLAND_NO_CRASHREPORTER=1 HYPRLAND_NO_RT=1 HYPRLAND_NO_SD_NOTIFY=1 HYPRLAND_NO_SD_VARS=1
    export LIBSEAT_BACKEND=noop LIBGL_ALWAYS_SOFTWARE=1 GSK_RENDERER=cairo QT_FORCE_STDERR_LOGGING=1
    # (the pretend card only shares pictures the plain way)
    export HYPRLAND_EGL_NO_MODIFIERS=1

    # (a message bus of its own, so that what it starts has that home folder too)
    exec 3>&1 4>&2
    KIRKSHELL_TEST_HOME=$HOME dbus-run-session -- bash "$0" "$script" >"$OUT/services.log" 2>&1
    exit
fi

# The session (the services' own messages stay in services.log)
exec 1>&3 2>&4 3>&- 4>&-

wait_for() {   # wait_for SECONDS COMMAND...: until it works
    local end=$((SECONDS + $1)); shift
    until "$@" >/dev/null 2>&1; do
        [ "$SECONDS" -lt "$end" ] || return 1
        sleep 0.2
    done
}
gone() { ! kill -0 "$1"; }
app() { "$@" >>"$OUT/apps.log" 2>&1 & }
shot() { grim "$OUT/$1.png"; }
ipc() { qs ipc -p "$KIRKSHELL_DIR/quickshell" call "$@"; }

LD_PRELOAD=$card start-hyprland -- --config "$here/hypr/hyprland.lua" >"$OUT/hyprland.log" 2>&1 &
hyprland=$!
started() { [ -S "$XDG_RUNTIME_DIR/wayland-1" ] && ls "$XDG_RUNTIME_DIR"/hypr/*/.socket.sock; }
if ! wait_for 15 started; then
    echo "Hyprland didn't start:" >&2
    tail -20 "$OUT/hyprland.log" >&2
    exit 1
fi
HYPRLAND_INSTANCE_SIGNATURE=$(basename "$(dirname "$XDG_RUNTIME_DIR"/hypr/*/.socket.sock)")
export WAYLAND_DISPLAY=wayland-1 HYPRLAND_INSTANCE_SIGNATURE
hyprctl configerrors | sed '/^$/d'
if [ -z "${NOSHELL:-}" ]; then
    # (what GTK apps look like: as kirkshell-gtk.service and kded do it)
    "$here/bin/kirkshell-gtk" on
    kded6 >"$OUT/kded.log" 2>&1 &
    qs -p "$here/quickshell" >"$OUT/shell.log" 2>&1 &
    answers() { qs ipc -p "$here/quickshell" show | grep -q target; }
    wait_for 20 answers || echo "The shell didn't start: see $OUT/shell.log" >&2
fi

# shellcheck disable=SC1090
source "$script"
result=$?

hyprctl dispatch 'hl.dsp.exit()' >/dev/null 2>&1
wait_for 5 gone "$hyprland" || { echo "Hyprland didn't end." >&2; result=1; }
for job in $(jobs -p); do kill "$job" 2>/dev/null; done
wait 2>/dev/null
exit "$result"
