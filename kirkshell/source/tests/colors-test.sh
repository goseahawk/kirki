#!/bin/bash
# Tests for share/kirkshell-colors.qml (how the installer puts a color scheme
# with an accent color into kdeglobals), on files in a folder of its own.
#   bash tests/colors-test.sh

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

colors() {   # colors KDEGLOBALS SCHEME ACCENT RESULT
    QML_XHR_ALLOW_FILE_READ=1 QML_XHR_ALLOW_FILE_WRITE=1 timeout 20 \
        /usr/lib/qt6/bin/qml --apptype core "$here/share/kirkshell-colors.qml" -- "$1" "$2" abc123 "$3" "$4" >/dev/null 2>&1
}

value() {   # value FILE GROUP KEY
    awk -v group="[$2]" -v key="$3" '
        /^\[/ { inside = ($0 == group); next }
        inside && index($0, key "=") == 1 { print substr($0, length(key) + 2); exit }' "$1"
}

# (names an address has to spell out)
dir="$tmp/a folder #1 50%20"
mkdir -p "$dir"
scheme="$dir/Pretend Dark.colors"
{
    for set in View Window Button Selection Tooltip Complementary Header; do
        printf '[Colors:%s]\nBackgroundNormal=31,32,37\nForegroundNormal=243,239,230\nForegroundNeutral=242,169,59\n' "$set"
        printf 'ForegroundLink=245,186,96\nDecorationFocus=242,169,59\nDecorationHover=242,169,59\n\n'
    done
    printf '[General]\nColorScheme=PretendDark\n\n[WM]\nactiveBackground=1,2,3\n\n[KDE]\ncontrast=4\n'
} >"$scheme"
cat >"$dir/kdeglobals" <<'END'
# a note
[General]
font=Inter,11
ColorScheme=BreezeLight

[Colors:Window]
BackgroundNormal=239,240,241
Mine=gone with the old colors

[KDE]
SingleClick=false
END

purple=155,110,243
new="$dir/new"
colors "$dir/kdeglobals" "$scheme" "$purple" "$new"
check "it works" 0 $?
check "the scheme's colors" 31,32,37 "$(value "$new" Colors:Window BackgroundNormal)"
check "the accent color round what has focus" "$purple" "$(value "$new" Colors:View DecorationFocus)"
check "and under the pointer" "$purple" "$(value "$new" Colors:Button DecorationHover)"
check "warnings keep their color" 242,169,59 "$(value "$new" Colors:Window ForegroundNeutral)"
check "selected items: the accent color over the background" 117,86,181 "$(value "$new" Colors:Selection BackgroundNormal)"
check "with white words" 255,255,255 "$(value "$new" Colors:Selection ForegroundNormal)"
check "title bars" 1,2,3 "$(value "$new" WM activeBackground)"
check "the old colors are gone" "" "$(value "$new" Colors:Window Mine)"
check "your font stays" Inter,11 "$(value "$new" General font)"
check "other settings too" false "$(value "$new" KDE SingleClick)"
check "and notes" 1 "$(grep -c '^# a note$' "$new")"
check "the scheme file's sum, to see it change" abc123 "$(value "$new" General ColorSchemeHash)"
check "the names are left to the installer" "BreezeLight " "$(value "$new" General ColorScheme) $(value "$new" General AccentColor)"
check "kdeglobals itself is left alone" 239,240,241 "$(value "$dir/kdeglobals" Colors:Window BackgroundNormal)"

colors "$dir/not there" "$scheme" "$purple" "$dir/new2"
check "no kdeglobals yet" "0 $purple" "$? $(value "$dir/new2" Colors:View DecorationFocus)"
colors "$dir/kdeglobals" "$dir/not there" "$purple" "$dir/new3"
check "no scheme: nothing is written" "1 no" "$? $([ -e "$dir/new3" ] && echo yes || echo no)"
colors "$dir/kdeglobals" "$scheme" purple "$dir/new4"
check "an accent color that isn't one: nothing is written" "1 no" "$? $([ -e "$dir/new4" ] && echo yes || echo no)"
colors "$dir/kdeglobals" "$scheme" "$purple" "$tmp/no folder/new"
check "nowhere to write it: it says so" 1 $?

echo "$checks checks, $failed failed"
[ "$failed" = 0 ]
