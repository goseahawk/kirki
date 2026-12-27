#!/bin/bash
# Tests for bin/kirkshell-start: what the session starts with (the mouse
# pointer, the language and formats, the first icon theme, scripts other
# packages leave), from made-up settings, with a pretend Hyprland that says
# what it was given.
#   bash tests/start-test.sh

here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
# (everything below works inside this folder only)
case $tmp in /*/*) [ -d "$tmp" ] ;; *) false ;; esac || { echo "Could not make a temporary folder." >&2; exit 1; }
trap 'rm -rf -- "$tmp"' EXIT
checks=0
failed=0

check() {   # check WHAT EXPECTED ACTUAL
    checks=$((checks + 1))
    if [ "$2" != "$3" ]; then
        failed=$((failed + 1))
        printf 'FAIL: %s\n  expected: %s\n  got:      %s\n' "$1" "$2" "$3"
    fi
}

mkdir -p "$tmp/bin"
cat >"$tmp/bin/start-hyprland" <<'EOF'
#!/bin/bash
env >"$PRETEND/env"
printf '%s\n' "$*" >"$PRETEND/asked"
exit 3
EOF
cat >"$tmp/bin/locale" <<'EOF'
#!/bin/bash
printf '%s\n' C C.utf8 de_DE.utf8 en_US.utf8 POSIX sr_RS@latin
EOF
cat >"$tmp/bin/kreadconfig6" <<'EOF'
#!/bin/bash
echo "$*" >>"$PRETEND/kreadconfig"
EOF
printf '#!/bin/bash\nexit 0\n' >"$tmp/bin/systemctl"
chmod +x "$tmp"/bin/*

# new NAME: a home and two folders with the computer's settings, all empty
new() {
    at=$tmp/$1
    mkdir -p "$at/home/.config" "$at/first" "$at/second" "$at/pretend"
}

# start [VAR=VALUE...]: what the session starts with goes to $given
start() {
    env -i PATH="$tmp/bin:$PATH" HOME="$at/home" PRETEND="$at/pretend" LANG=en_US.UTF-8 \
        XDG_CONFIG_DIRS="$at/first:$at/second" "$@" bash "$here/bin/kirkshell-start"
    status=$?
    given=$(cat "$at/pretend/env")
}
# value VAR: what the session has in it ("-" if it doesn't have it)
value() {
    local line
    line=$(grep -m 1 "^$1=" <<<"$given") || { echo -; return; }
    printf '%s\n' "${line#*=}"
}

# ---------------------------------------------------------------- nothing set
new empty
start
check "Hyprland gets Kirkshell's settings" "-- --config $here/hypr/hyprland.lua" "$(cat "$at/pretend/asked")"
check "what Hyprland ends with is passed on" 3 "$status"
check "the pointer, unless one was picked" breeze_cursors "$(value XCURSOR_THEME)"
check "its size, unless one was picked" 24 "$(value XCURSOR_SIZE)"
check "the language stays the computer's" en_US.UTF-8 "$(value LANG)"
check "no formats of their own" - "$(value LC_TIME)"
check "no other languages" - "$(value LANGUAGE)"
check "where Kirkshell is" "$here" "$(value KIRKSHELL_DIR)"

# ------------------------------------------- the computer's settings and yours
new both
printf '[Mouse]\ncursorTheme=Second\ncursorSize=32\n' >"$at/second/kcminputrc"
printf '[Mouse]\ncursorTheme=First\n' >"$at/first/kcminputrc"
start
check "of the computer's settings, the first folder wins" First "$(value XCURSOR_THEME)"
check "the other fills in the rest" 32 "$(value XCURSOR_SIZE)"
printf '[Mouse]\ncursorTheme=Yours\n' >"$at/home/.config/kcminputrc"
start
check "yours win over the computer's" Yours "$(value XCURSOR_THEME)"
check "and leave what you didn't set" 32 "$(value XCURSOR_SIZE)"
printf '[Mouse]\ncursorSize[$d]\n' >"$at/home/.config/kcminputrc"
start
check "a setting taken out isn't the computer's either" 24 "$(value XCURSOR_SIZE)"
mkdir -p "$at/elsewhere"
printf '[Mouse]\ncursorTheme=Elsewhere\n' >"$at/elsewhere/kcminputrc"
start XDG_CONFIG_HOME="$at/elsewhere"
check "your settings in another folder" Elsewhere "$(value XCURSOR_THEME)"

# ------------------------------------------------------ files as KDE has them
new odd
{
    printf '%s\n' '# cursorTheme=A Comment' 'cursorTheme=No Group' '[$Version]' 'cursorTheme=Version' '' \
        '[Libinput][1452][613][Apple Inc. Magic Trackpad]' 'cursorTheme=Trackpad' '' \
        '[Mouse]' '  cursorTheme = Bibata Modern = Ice  ' 'cursorSize[$e]=48' \
        '[Mouse][Sub]' 'cursorSize=1' '[Mouse Extra]' 'cursorSize=2' '[Keyboard]'
    printf 'cursorTheme=Keyboard'   # (no new line at the end)
} >"$at/home/.config/kcminputrc"
start
check "a name with spaces and =, and spaces around it" "Bibata Modern = Ice" "$(value XCURSOR_THEME)"
check "a marked setting, and groups with names like it" 48 "$(value XCURSOR_SIZE)"

# --------------------------------------------------------- language and formats
new language
printf '%s\n' '[Formats]' LANG=de_DE.UTF-8 LC_TIME=sr_RS@latin LC_PAPER=fr_FR.UTF-8 LC_NUMERIC=C LC_MONETARY= '' \
    '[Translations]' LANGUAGE=de:en_US >"$at/home/.config/plasma-localerc"
start 2>/dev/null   # (bash warns of those this computer really doesn't have)
check "the language picked" de_DE.UTF-8 "$(value LANG)"
check "another country's dates" sr_RS@latin "$(value LC_TIME)"
check "numbers" C "$(value LC_NUMERIC)"
check "not what the computer doesn't have" - "$(value LC_PAPER)"
check "nor what is empty" - "$(value LC_MONETARY)"
check "the languages of apps" de:en_US "$(value LANGUAGE)"

# ------------------------------------------------------------- the first icons
if [ -e /usr/lib/qt6/plugins/platformthemes/KDEPlasmaPlatformTheme6.so ]; then
    check "Plasma's part for the look of apps" kde "$(value QT_QPA_PLATFORMTHEME)"
else
    # icons: what qt6ct is told
    icons() { sed -n '/^\[Appearance\]$/,/^\[/s/^icon_theme=//p' "$at/home/.config/qt6ct/qt6ct.conf"; }
    check "apps look as qt6ct says" qt6ct "$(value QT_QPA_PLATFORMTHEME)"
    check "with Breeze's icons unless others were picked" breeze "$(icons)"
    new icons
    printf '[General]\nTheme=Not This\n[Icons]\nTheme=My Icons\n' >"$at/home/.config/kdeglobals"
    start
    check "the icons picked" "My Icons" "$(icons)"
    printf '[Appearance]\nicon_theme=From Before\n' >"$at/home/.config/qt6ct/qt6ct.conf"
    start
    check "a file that is there stays" "From Before" "$(icons)"
fi

# ----------------------------------------------- scripts other packages leave
new scripts
for dir in first second home/.config; do
    mkdir -p "$at/$dir/plasma-workspace/env"
    printf 'export RAN="${RAN:-}%s "\n' "$dir" >"$at/$dir/plasma-workspace/env/one.sh"
done
start
check "scripts for the start of a session, yours last" "second first home/.config " "$(value RAN)"

# KDE's program for reading settings takes longer to start than all the rest
check "the start doesn't wait for KDE's program" "" "$(cat "$tmp"/*/pretend/kreadconfig 2>/dev/null)"

printf '%d checks, %d failed\n' "$checks" "$failed"
[ "$failed" = 0 ]
