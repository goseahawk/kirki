#!/bin/bash
# Tests for "kirkshell idle": the settings for what happens when the computer
# is left alone (made from Kirkshell Settings > Power), and the checks they
# run, on a made-up /proc and /sys with a pretend hyprctl and busctl.
#   bash tests/idle-test.sh

here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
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

export KIRKSHELL_SYS=$tmp/sys KIRKSHELL_PROC=$tmp/proc XDG_CONFIG_HOME=$tmp/config PRETEND=$tmp/pretend
export PATH=$tmp/bin:$PATH
mkdir -p "$tmp/bin" "$XDG_CONFIG_HOME/kirkshell" "$PRETEND"

# hyprctl: the screens Hyprland has on, one name a line in $PRETEND/screens
# (no file: Hyprland doesn't answer)
cat >"$tmp/bin/hyprctl" <<'EOF'
#!/bin/bash
[ "$1" = monitors ] && [ -f "$PRETEND/screens" ] || exit 1
while read -r name; do
    printf 'Monitor %s (ID 0):\n\t1920x1080@60.00000 at 0x0\n\tdescription: Pretend\n\tdpmsStatus: 0\n\n' "$name"
done <"$PRETEND/screens"
EOF
# busctl: what logind does when the lid closes ($PRETEND/lid-action)
cat >"$tmp/bin/busctl" <<'EOF'
#!/bin/bash
[ -f "$PRETEND/lid-action" ] || exit 1
printf 's "%s"\n' "$(cat "$PRETEND/lid-action")"
EOF
chmod +x "$tmp/bin/hyprctl" "$tmp/bin/busctl"

# computer LID POWER: a laptop with its lid open or closed (or "none": a
# desktop computer), plugged in (1), on battery (0) or with no mains power
# at all ("none")
computer() {
    rm -rf -- "$KIRKSHELL_SYS" "$KIRKSHELL_PROC" "$PRETEND"
    mkdir -p "$KIRKSHELL_SYS/class/power_supply" "$KIRKSHELL_PROC/acpi/button" "$PRETEND"
    if [ "$1" != none ]; then
        mkdir -p "$KIRKSHELL_PROC/acpi/button/lid/LID0"
        printf 'state:      %s\n' "$1" >"$KIRKSHELL_PROC/acpi/button/lid/LID0/state"
        mkdir -p "$KIRKSHELL_SYS/class/power_supply/BAT0"
        echo Battery >"$KIRKSHELL_SYS/class/power_supply/BAT0/type"
    fi
    if [ "$2" != none ]; then
        mkdir -p "$KIRKSHELL_SYS/class/power_supply/ADP1"
        echo Mains >"$KIRKSHELL_SYS/class/power_supply/ADP1/type"
        echo "$2" >"$KIRKSHELL_SYS/class/power_supply/ADP1/online"
    fi
    echo suspend >"$PRETEND/lid-action"
    : >"$PRETEND/screens"
}
screens() { printf '%s\n' "$@" >"$PRETEND/screens"; }
answer() { "$here/bin/kirkshell" idle "$1" && echo yes || echo no; }

# ---- With the lid closed, no monitor and no charger, the computer sleeps
computer closed 0
screens eDP-1
check "lid closed, on battery, only the laptop screen" yes "$(answer lid-alone)"
: >"$PRETEND/screens"
check "lid closed, on battery, no screen on at all" yes "$(answer lid-alone)"
screens FALLBACK
check "only Hyprland's stand-in screen" yes "$(answer lid-alone)"
screens HEADLESS-2
check "only a screen inside Hyprland (for sharing)" yes "$(answer lid-alone)"
screens DP-1
check "a monitor on: stays awake" no "$(answer lid-alone)"
screens eDP-1 HDMI-A-1
check "the laptop screen and a monitor on: stays awake" no "$(answer lid-alone)"
rm -f "$PRETEND/screens"
check "Hyprland doesn't answer: stays awake" no "$(answer lid-alone)"
: >"$PRETEND/screens"
echo ignore >"$PRETEND/lid-action"
check "logind set to do nothing with the lid: stays awake" no "$(answer lid-alone)"
echo lock >"$PRETEND/lid-action"
check "logind set to lock with the lid: stays awake" no "$(answer lid-alone)"
echo hibernate >"$PRETEND/lid-action"
check "logind set to hibernate: sleeps" yes "$(answer lid-alone)"
rm -f "$PRETEND/lid-action"
check "logind not answering: sleeps" yes "$(answer lid-alone)"

computer closed 1
check "plugged in: stays awake" no "$(answer lid-alone)"
computer open 0
check "lid open: stays awake" no "$(answer lid-alone)"
computer none 1
check "no lid: stays awake" no "$(answer lid-alone)"

# ---- On battery or plugged in
computer open 0
check "on battery" yes "$(answer on-battery)"
check "on battery: not plugged in" no "$(answer plugged-in)"
computer open 1
check "plugged in: not on battery" no "$(answer on-battery)"
check "plugged in" yes "$(answer plugged-in)"
computer none none
check "no mains power at all (a computer without a battery): never on battery" no "$(answer on-battery)"

# ---- The settings hypridle is given
listener() {   # listener COMMENT: that listener's lines
    printf '%s\n' "$config" | sed -n "/^# $1\$/,/^}/p"
}
computer open 1
config=$("$here/bin/kirkshell" idle config)
lid_listener=$(listener 'Sleep with the lid closed, no monitor and no charger')
check "a laptop: sleeps with the lid closed and nothing plugged in" \
    "timeout = 60|condition_cmd = kirkshell idle lid-alone|condition_retry = 30|on-timeout = systemctl suspend" \
    "$(printf '%s\n' "$lid_listener" | sed -n 's/^ *//; /=/p' | paste -sd '|')"
check "on battery: sleeps after 15 minutes, looking again every minute" \
    "timeout = 900|condition_cmd = kirkshell idle on-battery|condition_retry = 60|on-timeout = systemctl suspend" \
    "$(listener 'Sleep on battery' | sed -n 's/^ *//; /=/p' | paste -sd '|')"
check "plugged in: never sleeps by default" "" "$(listener 'Sleep when plugged in')"
echo '{ "sleepPluggedIn": 3600, "sleepOnBattery": 0 }' >"$XDG_CONFIG_HOME/kirkshell/settings.json"
config=$("$here/bin/kirkshell" idle config)
check "plugged in after an hour, looking again every minute" \
    "timeout = 3600|condition_cmd = kirkshell idle plugged-in|condition_retry = 60|on-timeout = systemctl suspend" \
    "$(listener 'Sleep when plugged in' | sed -n 's/^ *//; /=/p' | paste -sd '|')"
check "on battery: never, as set" "" "$(listener 'Sleep on battery')"
check "the lid rule stays when idle sleep is off" yes \
    "$([ -n "$(listener 'Sleep with the lid closed, no monitor and no charger')" ] && echo yes || echo no)"
rm -f "$XDG_CONFIG_HOME/kirkshell/settings.json"
computer none 1
config=$("$here/bin/kirkshell" idle config)
check "a desktop computer: no lid rule" "" "$(listener 'Sleep with the lid closed, no monitor and no charger')"

echo "$checks checks, $failed failed"
[ "$failed" -eq 0 ]
