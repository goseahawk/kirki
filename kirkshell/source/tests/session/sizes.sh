# Do apps open again the way they were closed: as big as they were, and
# maximized if they were? With real apps, those of them that are installed:
#   NOSHELL=1 bash tests/session/run.sh tests/session/sizes.sh
# shellcheck shell=bash

checks=0
failed=0

check() {   # check WHAT EXPECTED ACTUAL
    checks=$((checks + 1))
    if [ "$2" != "$3" ]; then
        failed=$((failed + 1))
        printf 'FAIL: %s\n  expected: %s\n  got:      %s\n' "$1" "$2" "$3"
    fi
}

# window CLASS: its address and its size, and "maximized" if it is
window() {
    hyprctl clients | awk -v class="$1" '
        function done() { if (its) print address, size maximized; its = 0; maximized = "" }
        /^Window / { done(); address = "0x" $2 }
        $1 == "size:" { size = $2; sub(",", "x", size) }
        $1 == "class:" { its = ($2 == class) }
        $1 == "tags:" && /kirkshell-maximized([, *]|$)/ { maximized = " maximized" }
        END { done() }' | head -1
}
address() { window "$1" | cut -d' ' -f1; }
size() { window "$1" | cut -d' ' -f2-; }
# (it is there, and as big as half a second ago)
steady() {
    local was
    was=$(size "$1")
    sleep 0.6
    [ -n "$was" ] && [ "$was" = "$(size "$1")" ]
}

try() {   # try CLASS COMMAND...
    local class=$1
    shift
    if ! command -v "$1" >/dev/null; then echo "($1 isn't installed)"; return; fi
    begin "$@"
    hyprctl dispatch "hl.dsp.window.resize({ x = 910, y = 650, window = 'address:$(address "$class")' })" >/dev/null
    wait_for 5 steady "$class"
    check "$1: made smaller" "910x650" "$(size "$class")"
    finish
    begin "$@"
    check "$1: as big as it was" "910x650" "$(size "$class")"
    toggle
    finish
    begin "$@"
    check "$1: maximized, as it was" "maximized" "$(size "$class" | cut -d' ' -f2)"
    toggle
    check "$1: back to its size" "910x650" "$(size "$class")"
    finish
}
begin() {
    app "$@"
    pid=$!
    wait_for 25 steady "$class" || echo "$1 didn't open"
}
toggle() {
    hyprctl dispatch "kirkshell.toggle_maximize('$(address "$class")')" >/dev/null
    wait_for 5 steady "$class"
}
finish() {
    hyprctl dispatch "kirkshell.close('$(address "$class")')" >/dev/null
    wait_for 10 gone "$pid"
}

try org.kde.konsole konsole
try org.kde.dolphin dolphin
try org.kde.kate kate
try org.gnome.Calculator gnome-calculator
try firefox firefox --no-remote about:blank
try chromium chromium --no-sandbox --test-type --no-first-run --no-default-browser-check --disable-gpu --password-store=basic about:blank

echo "$checks checks, $failed failed"
[ "$failed" = 0 ]
