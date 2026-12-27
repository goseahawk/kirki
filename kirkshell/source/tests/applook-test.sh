#!/bin/bash
# Tests for quickshell/services/AppLook.qml (which icon theme apps get in light
# and dark mode), in Quickshell without a screen, with home folders of its own.
#   bash tests/applook-test.sh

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

# A shell with nothing but AppLook in it
mkdir "$tmp/shell"
ln -s "$here/quickshell/common" "$here/quickshell/services" "$tmp/shell/"
cat >"$tmp/shell/shell.qml" <<'END'
import QtQuick
import Quickshell
import qs.services

ShellRoot {
    settings.watchFiles: false
    Component.onCompleted: AppLook.start()
}
END

light=243,239,230
dark=31,32,37

# look WHAT COLOR THEME YOURS SYSTEM: the icon theme apps get when windows are
# in COLOR and THEME is picked, with those icon themes in the home folder and in
# the system's folders. It goes to the file got
look() {
    local home="$tmp/$1/my home" system="$tmp/$1/system" run="$tmp/$1/run" conf t qs
    mkdir -p "$home/.config" "$home/.local/share/icons" "$system/more" "$system/share/icons" "$run"
    chmod 700 "$run"
    for t in $4; do mkdir "$home/.local/share/icons/$t"; done
    for t in $5; do mkdir "$system/share/icons/$t"; done
    printf '[Colors:Window]\nBackgroundNormal=%s\n\n[Icons]\nTheme=%s\n' "$2" "$3" >"$home/.config/kdeglobals"
    conf=$home/.config/qt6ct/qt6ct.conf
    env -i PATH="$PATH" LANG=C.UTF-8 HOME="$home" XDG_RUNTIME_DIR="$run" XDG_DATA_DIRS="$system/more:$system/share" \
        QT_QPA_PLATFORM=offscreen QT_QPA_PLATFORMTHEME=qt6ct QT_FORCE_STDERR_LOGGING=1 \
        timeout 20 qs -p "$tmp/shell" >"$tmp/$1/log" 2>&1 &
    qs=$!
    for _ in $(seq 200); do
        if [ -s "$conf" ] || ! kill -0 "$qs" 2>/dev/null; then break; fi
        sleep 0.1
    done
    kill "$qs" 2>/dev/null
    wait "$qs" 2>/dev/null
    sed -n 's/^icon_theme=//p' "$conf" >"$tmp/$1/got" 2>/dev/null || tail -n 5 "$tmp/$1/log" >"$tmp/$1/got"
}
names=() expected=() running=()
try() {   # try WHAT EXPECTED COLOR THEME YOURS SYSTEM (several at once)
    names+=("$1") expected+=("$2")
    look "$1" "${@:3}" &
    running+=($!)
    if [ ${#running[@]} -ge 4 ]; then wait "${running[@]}"; running=(); fi
}

both="kirkus kirkus-light"
try "yours, light" kirkus-light "$light" kirkus "$both" ""
try "yours, dark" kirkus "$dark" kirkus "$both" ""
try "yours, dark, with the light ones picked" kirkus "$dark" kirkus-light "$both" ""
# (a Kirkus computer)
try "the system's, light" kirkus-light "$light" kirkus "" "$both"
try "the system's, dark" kirkus "$dark" kirkus "" "$both"
try "the system's, dark, with the light ones picked" kirkus "$dark" kirkus-light "" "$both"
try "one of each, light" kirkus-light "$light" kirkus kirkus kirkus-light
try "one of each, dark" kirkus "$dark" kirkus-light kirkus kirkus-light
try "no light ones" kirkus "$light" kirkus kirkus kirkus
try "no dark ones" kirkus-light "$dark" kirkus-light "" kirkus-light
try "Breeze, dark" breeze-dark "$dark" breeze "" "$both"
try "others stay" Other "$light" Other Other "$both"
wait "${running[@]}"
for i in "${!names[@]}"; do check "${names[$i]}" "${expected[$i]}" "$(cat "$tmp/${names[$i]}/got")"; done

echo "$checks checks, $failed failed"
[ "$failed" = 0 ]
