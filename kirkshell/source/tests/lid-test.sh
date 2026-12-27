#!/bin/bash
# Tests for bin/kirkshell-lid (the computer stays awake with the lid closed
# while a monitor is in use, also through logging out), on a made-up /proc and
# /sys with a pretend systemd-inhibit, loginctl and systemctl: a MacBook Air
# with its own screen and two monitor ports.
#   bash tests/lid-test.sh

here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
pids=()
trap 'kill "${pids[@]}" 2>/dev/null; rm -rf -- "$tmp"' EXIT
checks=0
failed=0

check() {   # check WHAT EXPECTED ACTUAL
    checks=$((checks + 1))
    if [ "$2" != "$3" ]; then
        failed=$((failed + 1))
        printf 'FAIL: %s\n  expected: %s\n  got:      %s\n' "$1" "$2" "$3"
    fi
}

export KIRKSHELL_SYS=$tmp/sys KIRKSHELL_PROC=$tmp/proc PRETEND=$tmp/pretend KIRKSHELL_LID_STEADY=1
export PATH=$tmp/bin:$PATH
mkdir -p "$tmp/bin"

# systemd-inhibit: holds the lid ("held" in $PRETEND/lid) until it is stopped
# ("free"); with $PRETEND/refuse, logind says no
cat >"$tmp/bin/systemd-inhibit" <<'EOF'
#!/bin/bash
[ -f "$PRETEND/refuse" ] && exit 1
printf '%s\n' "$@" >"$PRETEND/asked"
trap 'echo free >"$PRETEND/lid"; kill "$child"; exit 0' TERM
echo $$ >"$PRETEND/holder"
echo held >"$PRETEND/lid"
sleep infinity &
child=$!
wait "$child"
EOF
# loginctl: the seat's active session is in $PRETEND/session
cat >"$tmp/bin/loginctl" <<'EOF'
#!/bin/bash
[ "$*" = "show-seat seat0 --property=ActiveSession --value" ] || exit 1
cat "$PRETEND/session"
touch "$PRETEND/session-read"
EOF
# systemctl: the computer's state ("stopping": shutting down) in $PRETEND/system
cat >"$tmp/bin/systemctl" <<'EOF'
#!/bin/bash
[ "$*" = is-system-running ] || exit 1
cat "$PRETEND/system"
EOF
chmod +x "$tmp/bin/"*

# port NAME STATUS ENABLED: a connector, as the kernel shows it
port() {
    mkdir -p "$KIRKSHELL_SYS/class/drm/$1"
    echo "$2" >"$KIRKSHELL_SYS/class/drm/$1/status"
    echo "$3" >"$KIRKSHELL_SYS/class/drm/$1/enabled"
}

# computer LID MONITOR: the lid open or closed; a monitor in DP-1 that is
# unplugged, plugged in with its picture off ("off") or on ("on"). Session 2
# (Kirkshell's) is the active one.
computer() {
    rm -rf -- "$KIRKSHELL_SYS" "$KIRKSHELL_PROC" "$PRETEND"
    mkdir -p "$KIRKSHELL_SYS/class/drm/card0" "$KIRKSHELL_SYS/class/drm/renderD128" \
        "$KIRKSHELL_PROC/acpi/button/lid/LID0" "$PRETEND"
    lid "$1"
    port card0-eDP-1 connected enabled
    monitor "$2"
    port card0-DP-2 disconnected disabled
    port card0-HDMI-A-1 disconnected disabled
    echo running >"$PRETEND/system"
    echo 2 >"$PRETEND/session"
}
lid() { printf 'state:      %s\n' "$1" >"$KIRKSHELL_PROC/acpi/button/lid/LID0/state"; }
monitor() {
    case $1 in
        unplugged) port card0-DP-1 disconnected disabled ;;
        off) port card0-DP-1 connected disabled ;;
        on) port card0-DP-1 connected enabled ;;
    esac
}
session() { echo "$1" >"$PRETEND/session"; }

# start [WAIT]: run it (waiting at most WAIT seconds once told to stop) until
# it holds the lid and knows which session is Kirkshell's
start() {
    local i
    rm -f "$PRETEND/lid" "$PRETEND/holder" "$PRETEND/session-read"
    KIRKSHELL_LID_WAIT=${1:-10} "$here/bin/kirkshell-lid" >"$tmp/said" 2>&1 &
    pid=$!
    pids+=("$pid")
    waitfor held 3
    for ((i = 0; i < 60; i++)); do
        [ -e "$PRETEND/session-read" ] && return 0
        sleep 0.05
    done
}
waitfor() {   # waitfor held|free SECONDS: until the lid is held or free
    local i
    for ((i = 0; i < $2 * 20; i++)); do
        [ "$(cat "$PRETEND/lid" 2>/dev/null)" = "$1" ] && return 0
        sleep 0.05
    done
    return 1
}
state() { cat "$PRETEND/lid" 2>/dev/null; }
# lets_go WHAT SECONDS WHY: it lets go of the lid within SECONDS, says why,
# and ends
lets_go() {
    local holder i
    holder=$(cat "$PRETEND/holder" 2>/dev/null)
    waitfor free "$2"
    check "$1: lets go of the lid" free "$(state)"
    for ((i = 0; i < 40; i++)); do
        kill -0 "$pid" 2>/dev/null || break
        sleep 0.05
    done
    if kill -0 "$pid" 2>/dev/null; then
        check "$1: ends" ended running
        kill "$pid"
    fi
    wait "$pid"
    check "$1: ends well" 0 "$?"
    check "$1: says why" "The lid is logind's again: $3" "$(cat "$tmp/said")"
    if [ -n "$holder" ] && kill -0 "$holder" 2>/dev/null; then
        check "$1: leaves nothing running" gone running
    fi
}

# ---- While it runs, the lid is held
computer closed on
start
check "holds the lid" held "$(state)"
check "asks logind for the lid" yes "$(grep -qx -- --what=handle-lid-switch "$PRETEND/asked" && grep -qx -- --mode=block "$PRETEND/asked" && echo yes)"

# ---- Stopped with the lid open (it was opened): lets go at once
lid open
kill -TERM "$pid"
lets_go "lid open" 1 "the lid is open"

# ---- Stopped with the lid closed and no monitor: lets go at once
computer closed unplugged
start
kill -TERM "$pid"
lets_go "no monitor" 1 "no monitor is plugged in"

# ---- Logging out with the lid closed and a monitor in use: the lid stays held
# until the login screen has the monitor on
computer closed on
start
kill -TERM "$pid"   # Hyprland is quitting; Kirkshell's session is still the active one
sleep 1.5
check "logging out: Kirkshell's own session doesn't count" held "$(state)"
monitor off         # Hyprland has quit and its monitors are off
session c1          # the login screen starts
sleep 1.2
check "logging out: the login screen without a monitor on" held "$(state)"
monitor on          # the login screen has the monitor on
sleep 0.5
check "logging out: waits for the login screen to stay up" held "$(state)"
lets_go "logging out" 3 "the login screen (or a new session) has a monitor on"

# ---- The laptop's own screen on doesn't count, a monitor on another port does
computer closed off
start
kill -TERM "$pid"
session c1
sleep 2
check "only the laptop's own screen on" held "$(state)"
port card1-HDMI-A-2 connected enabled
lets_go "a monitor on another port" 3 "the login screen (or a new session) has a monitor on"

# ---- While it waits: the lid opens, the monitor is unplugged, the computer
# shuts down
computer closed off
start
kill -TERM "$pid"
sleep 0.6
lid open
lets_go "the lid opens while it waits" 1 "the lid is open"

computer closed off
start
kill -TERM "$pid"
sleep 0.6
monitor unplugged
lets_go "the monitor is unplugged while it waits" 1 "no monitor is plugged in"

computer closed on
start
kill -TERM "$pid"
sleep 0.6
echo stopping >"$PRETEND/system"
lets_go "shutting down" 1 "the computer is shutting down"

# ---- Nothing changes: lets go after the longest wait
computer closed on
start 3
kill -TERM "$pid"
sleep 1.5
check "nothing changes: still held after a while" held "$(state)"
lets_go "nothing changes" 3 "no monitor came on within 3 seconds"

# ---- logind says no: it ends (and the service shows it failed)
computer closed on
touch "$PRETEND/refuse"
KIRKSHELL_LID_WAIT=10 "$here/bin/kirkshell-lid" >"$tmp/said" 2>&1 &
pid=$!
pids+=("$pid")
for ((i = 0; i < 40; i++)); do
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.05
done
check "logind says no: ends" ended "$(kill -0 "$pid" 2>/dev/null && echo running || echo ended)"
wait "$pid"
check "logind says no: fails" 1 "$?"

# ---- The service lets the script wait, and the session doesn't wait for it
unit=$here/systemd/kirkshell-lid.service
check "service runs the script" yes "$(grep -qx 'ExecStart=%h/.local/share/kirkshell/bin/kirkshell-lid' "$unit" && echo yes)"
check "service sends the stop signal to the script alone" yes "$(grep -qx 'KillMode=mixed' "$unit" && echo yes)"
timeout=$(sed -n 's/^TimeoutStopSec=//p' "$unit")
check "service gives it longer than its longest wait" yes "$([ "${timeout:-0}" -gt 60 ] && echo yes)"
check "the session doesn't wait for it as it ends" yes \
    "$(grep -q 'systemctl --user stop --no-block kirkshell-lid.service' "$here/bin/kirkshell-start" && echo yes)"

echo "lid: $checks checks, $failed failed"
[ "$failed" -eq 0 ]
