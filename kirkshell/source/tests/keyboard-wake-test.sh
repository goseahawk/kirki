#!/bin/bash
# Tests for share/kirkshell-keyboard-wake (USB keyboards waking the computer
# from sleep), on a made-up /sys: a MacBook Air with its USB controller's
# wakeup turned off (as Kirkus does), its built-in keyboard and trackpad and
# Bluetooth, a USB keyboard and a trackpad on a hub, and an Apple keyboard
# with USB ports of its own and a mouse in one of them.
#   bash tests/keyboard-wake-test.sh

here=$(cd "$(dirname "$0")/.." && pwd)
hook=$here/share/kirkshell-keyboard-wake
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
checks=0
failed=0
declare -A where   # where each device is, under the controller

check() {   # check WHAT EXPECTED ACTUAL
    checks=$((checks + 1))
    if [ "$2" != "$3" ]; then
        failed=$((failed + 1))
        printf 'FAIL: %s\n  expected: %s\n  got:      %s\n' "$1" "$2" "$3"
    fi
}

# device PATH WAKEUP PRODUCT REMOVABLE [CLASS/SUBCLASS/PROTOCOL...]: a USB
# device on the controller, with its interfaces
device() {
    local path=$1 wakeup=$2 product=$3 removable=$4 name=${1##*/} i=0 intf c s p
    shift 4
    local dir=$pci/$path
    where[$name]=$path
    mkdir -p "$dir/power"
    printf '%s\n' "$wakeup" >"$dir/power/wakeup"
    [ -z "$product" ] || printf '%s\n' "$product" >"$dir/product"
    [ -z "$removable" ] || printf '%s\n' "$removable" >"$dir/removable"
    ln -s "../../../devices/pci0000:00/0000:00:14.0/$path" "$sys/bus/usb/devices/$name"
    for intf in "$@"; do
        IFS=/ read -r c s p <<<"$intf"
        mkdir -p "$dir/$name:1.$i"
        echo "$c" >"$dir/$name:1.$i/bInterfaceClass"
        echo "$s" >"$dir/$name:1.$i/bInterfaceSubClass"
        echo "$p" >"$dir/$name:1.$i/bInterfaceProtocol"
        ln -s "../../../devices/pci0000:00/0000:00:14.0/$path/$name:1.$i" "$sys/bus/usb/devices/$name:1.$i"
        i=$((i + 1))
    done
}

# A MacBook Air (with Kirkus): wakeup is off for its USB controller
mac() {
    sys=$tmp/sys
    pci=$sys/devices/pci0000:00/0000:00:14.0
    rm -rf -- "$sys" "$tmp/saved"
    mkdir -p "$pci/power" "$sys/bus/usb/devices"
    echo "${1:-disabled}" >"$pci/power/wakeup"
    device usb1 disabled "xHCI Host Controller" ""
    device usb2 disabled "xHCI Host Controller" ""
    device usb1/1-3 enabled "Apple Internal Keyboard / Trackpad" unknown 03/01/01 03/00/00 03/00/00
    device usb1/1-8 disabled "BRCM20702 Hub" fixed 09/00/00
    device usb1/1-8/1-8.3 enabled "Bluetooth USB Host Controller" fixed e0/01/01 e0/01/01 ff/01/01
    device usb1/1-1 disabled "USB2.0 Hub" removable 09/00/00
    device usb1/1-1/1-1.2 enabled "USB Keyboard" removable 03/01/01 03/00/00
    device usb1/1-1/1-1.4 disabled "Magic Trackpad" removable 03/00/00 03/00/00
    device usb1/1-2 disabled "Keyboard Hub" unknown 09/00/00
    device usb1/1-2/1-2.2 enabled "Apple Keyboard" fixed 03/01/01 03/00/00
    device usb1/1-2/1-2.3 disabled "USB Optical Mouse" removable 03/01/02
    device usb2/2-1 disabled "Card Reader" fixed 08/06/50
    # a device that can't wake anything: its power/wakeup is empty
    device usb2/2-2 "" "USB Storage" removable 08/06/50
}

unplug() {   # unplug NAME...
    local name
    for name in "$@"; do rm -f -- "$sys/bus/usb/devices/$name" "$sys/bus/usb/devices/$name":*; done
}

wakeups() {   # what each device's power/wakeup says (plugged in or not)
    local name out=""
    for name in usb1 usb2 1-1 1-1.2 1-1.4 1-2 1-2.2 1-2.3 1-3 1-8 1-8.3 2-1 2-2; do
        out="$out $name=$(cat "$pci/${where[$name]}/power/wakeup")"
    done
    echo "controller=$(cat "$pci/power/wakeup")$out"
}

pick() {   # pick NAME...: just those, from wakeups
    local name all out=()
    all=$(wakeups | tr ' ' '\n')
    for name in "$@"; do
        out+=("$(awk -F= -v n="$name" '$1 == n' <<<"$all")")
    done
    echo "${out[*]}"
}

settings() {   # settings on|off|none
    case $1 in
        on) printf '{\n    "doNotDisturb": false,\n    "keyboardWake": true,\n    "pinned": [\n    ]\n}\n' >"$tmp/settings.json" ;;
        off) printf '{\n    "doNotDisturb": false,\n    "keyboardWake": false,\n    "pinned": [\n    ]\n}\n' >"$tmp/settings.json" ;;
        none) rm -f -- "$tmp/settings.json" ;;
    esac
}

hook() {   # run it; what it says goes in $tmp/said
    KIRKSHELL_SYS=$sys KIRKSHELL_SAVED=$tmp/saved KIRKSHELL_SETTINGS=$tmp/settings.json $shell "$hook" "$@" >"$tmp/said"
}

said() { cat "$tmp/said"; }

all_off_but_keyboards="controller=enabled usb1=disabled usb2=disabled 1-1=disabled 1-1.2=enabled 1-1.4=disabled 1-2=disabled 1-2.2=enabled 1-2.3=disabled 1-3=disabled 1-8=disabled 1-8.3=disabled 2-1=disabled 2-2="

for shell in dash "bash --posix"; do
    command -v "${shell%% *}" >/dev/null || continue
    echo "== $shell"

    # The Mac, a USB keyboard plugged in: the keyboards wake it, nothing else
    mac; settings on
    before=$(wakeups)
    check "Mac: as Kirkus leaves it" "controller=disabled usb1=disabled usb2=disabled 1-1=disabled 1-1.2=enabled 1-1.4=disabled 1-2=disabled 1-2.2=enabled 1-2.3=disabled 1-3=enabled 1-8=disabled 1-8.3=enabled 2-1=disabled 2-2=" "$before"
    hook pre suspend
    check "Mac: before sleep" "$all_off_but_keyboards" "$(wakeups)"
    check "Mac: says so" "Kirkshell: USB keyboards can wake the computer: 1-1.2 1-2.2 (controller 0000:00:14.0)" "$(said)"
    hook post suspend
    check "Mac: after waking up" "$before" "$(wakeups)"
    check "Mac: nothing left over" "no" "$([ -e "$tmp/saved" ] && echo yes || echo no)"

    # The same with no settings file, and with other sleeps
    settings none
    for how in suspend hybrid-sleep suspend-then-hibernate; do
        hook pre $how
        check "Mac, no settings, $how" "$all_off_but_keyboards" "$(wakeups)"
        hook post $how
        check "Mac, no settings, after $how" "$before" "$(wakeups)"
    done
    hook pre hibernate
    check "Mac: hibernate leaves it" "$before" "$(wakeups)"
    hook post hibernate
    check "Mac: after hibernate" "$before" "$(wakeups)"

    # Root hub and hub wakeup turned on by hand: plugging in doesn't wake
    # it (root hubs off), the hubs above a keyboard stay as they are
    echo enabled >"$pci/usb1/power/wakeup"
    echo enabled >"$pci/usb1/1-1/power/wakeup"
    echo enabled >"$pci/usb1/1-8/power/wakeup"
    hook pre suspend
    check "Mac, hubs on: usb1 off, 1-1 kept, 1-8 off" "controller=enabled usb1=disabled 1-1=enabled 1-8=disabled" \
        "$(pick controller usb1 1-1 1-8)"
    hook post suspend
    check "Mac, hubs on: put back" "usb1=enabled 1-1=enabled 1-8=enabled" \
        "$(pick usb1 1-1 1-8)"

    # A keyboard whose wakeup was off gets it on, then off again
    mac; settings on
    echo disabled >"$pci/usb1/1-1/1-1.2/power/wakeup"
    before=$(wakeups)
    hook pre suspend
    check "Mac, keyboard wake off: on for sleep" "$all_off_but_keyboards" "$(wakeups)"
    hook post suspend
    check "Mac, keyboard wake off: back off" "$before" "$(wakeups)"

    # Only the built-in keyboard: nothing changes
    mac; settings on
    unplug 1-1.2 1-2.2
    before=$(wakeups)
    hook pre suspend
    check "Mac, built-in keyboard only" "$before" "$(wakeups)"
    check "Mac, built-in keyboard only: quiet" "" "$(said)"
    check "Mac, built-in keyboard only: nothing saved" "no" "$([ -e "$tmp/saved" ] && echo yes || echo no)"
    hook post suspend
    check "Mac, built-in keyboard only: after" "$before" "$(wakeups)"

    # Just the Apple keyboard (ports of its own): it counts as plugged in
    mac; settings on
    unplug 1-1.2
    hook pre suspend
    check "Mac, Apple keyboard with ports" "controller=enabled 1-2=disabled 1-2.2=enabled 1-2.3=disabled 1-3=disabled" \
        "$(pick controller 1-2 1-2.2 1-2.3 1-3)"
    hook post suspend

    # Turned off in the settings: no keyboard wakes it, built-in or not
    mac; settings off
    before=$(wakeups)
    hook pre suspend
    check "Mac, setting off" "controller=disabled usb1=disabled usb2=disabled 1-1=disabled 1-1.2=disabled 1-1.4=disabled 1-2=disabled 1-2.2=disabled 1-2.3=disabled 1-3=disabled 1-8=disabled 1-8.3=enabled 2-1=disabled 2-2=" "$(wakeups)"
    hook post suspend
    check "Mac, setting off: after" "$before" "$(wakeups)"

    # A sleep that never finished ("post" never ran): put back first
    mac; settings on
    before=$(wakeups)
    hook pre suspend
    hook pre suspend
    check "Mac, twice before sleep" "$all_off_but_keyboards" "$(wakeups)"
    hook post suspend
    check "Mac, twice before sleep: after" "$before" "$(wakeups)"
    settings off
    hook pre suspend
    settings on
    hook pre suspend
    check "Mac, setting changed between: on" "$all_off_but_keyboards" "$(wakeups)"
    hook post suspend
    check "Mac, setting changed between: after" "$before" "$(wakeups)"
    hook post suspend
    check "Mac: post twice" "$before" "$(wakeups)"

    # A computer whose USB controller can wake it (most): left alone
    mac enabled; settings on
    before=$(wakeups)
    hook pre suspend
    check "PC: left alone" "$before" "$(wakeups)"
    check "PC: quiet" "" "$(said)"
    hook post suspend
    check "PC: after" "$before" "$(wakeups)"
    settings off
    hook pre suspend
    check "PC, setting off" "controller=enabled 1-1.2=disabled 1-2.2=disabled 1-3=disabled 1-8.3=enabled" \
        "$(pick controller 1-1.2 1-2.2 1-3 1-8.3)"
    hook post suspend
    check "PC, setting off: after" "$before" "$(wakeups)"

    # The setting is read from the settings of whoever is using the computer
    mkdir -p "$tmp/bin" "$tmp/home/.config/kirkshell"
    printf '#!/bin/sh\ncase "$1 $2" in "show-seat seat0") cat %s/session ;; "show-session 7") echo tester ;; esac\n' "$tmp" >"$tmp/bin/loginctl"
    printf '#!/bin/sh\n[ "$1 $2" = "passwd tester" ] && echo "tester:x:1000:1000::%s/home:/bin/bash"\n' "$tmp" >"$tmp/bin/getent"
    chmod +x "$tmp/bin/loginctl" "$tmp/bin/getent"
    user_hook() {
        PATH=$tmp/bin:$PATH KIRKSHELL_SYS=$sys KIRKSHELL_SAVED=$tmp/saved $shell "$hook" "$@" >"$tmp/said"
    }
    mac enabled
    before=$(wakeups)
    echo 7 >"$tmp/session"
    settings off; cp "$tmp/settings.json" "$tmp/home/.config/kirkshell/settings.json"
    user_hook pre suspend
    check "user's setting off" "1-1.2=disabled 1-3=disabled" "$(pick 1-1.2 1-3)"
    user_hook post suspend
    check "user's setting off: after" "$before" "$(wakeups)"
    : >"$tmp/session"   # nobody logged in: on
    user_hook pre suspend
    check "nobody logged in" "$before" "$(wakeups)"
    user_hook post suspend

    # No USB at all
    sys=$tmp/empty
    mkdir -p "$sys"
    hook pre suspend
    check "no USB: quiet" "" "$(said)"
    hook post suspend
    check "no USB: nothing saved" "no" "$([ -e "$tmp/saved" ] && echo yes || echo no)"
done

echo "$checks checks, $failed failed"
[ "$failed" = 0 ]
