#!/bin/bash
# Checks for Kirkshell's line icons (quickshell/common/lineicons.js): that every
# one the shell and the login screen ask for is there, that none is there for
# nothing, and that their license is with them.
#   bash tests/lineicons-test.sh

here=$(cd "$(dirname "$0")/.." && pwd)
icons=$here/quickshell/common/lineicons.js
checks=0
failed=0

check() {   # check WHAT EXPECTED ACTUAL
    checks=$((checks + 1))
    if [ "$2" != "$3" ]; then
        failed=$((failed + 1))
        printf 'FAIL: %s\n  expected: %s\n  got:      %s\n' "$1" "$2" "$3"
    fi
}

mapfile -t files < <(find "$here/quickshell" "$here/share/sddm" \( -name '*.qml' -o -name '*.js' \) ! -name lineicons.js | sort)

# ---------------------------------------------------------------- what is there

# list NAME...: the lines of these lists in lineicons.js
list() {
    local name
    for name; do sed -n "/^const $name = {/,/^};/p" "$icons"; done
}
drawn=$(list lucide own | sed -n 's/^    "\([^"]*\)": .*/\1/p' | sort)
# (other names for them, as "NAME DRAWING")
others=$(list others | grep -o '"[^"]*": "[^"]*"' | tr -d '":')
signs=$(list signs | grep -o '"[^"]*": "[^"]*"' | tr -d '":')

check "there are icons" yes "$([ "$(wc -l <<<"$drawn")" -gt 50 ] && [ -n "$others" ] && [ -n "$signs" ] && echo yes)"
check "none is there twice" "" "$(uniq -d <<<"$drawn")"
check "nor has two other names' worth" "" "$(printf '%s\n' "$others" "$signs" | cut -d' ' -f1 | sort | uniq -d)"
check "in order, to be found" "$(list lucide | sed -n 's/^    "\([^"]*\)": .*/\1/p' | LC_ALL=C sort)" \
    "$(list lucide | sed -n 's/^    "\([^"]*\)": .*/\1/p')"
check "each is a path" "" "$(list lucide own | grep '": "' | grep -vE '^    "[a-z0-9-]+": "M[-MmLlHhVvCcSsQqTtAaZz0-9., ]+",?$')"

# has NAME: whether LineIcon has something to draw for it
has() {
    case $1 in
        wifi-level-[0-4] | volume-level-[0-2] | battery-level-[0-9] | battery-level-[1-9][0-9] | battery-level-100) return 0 ;;
        *-filled) grep -qxF -- "${1%-filled}" <<<"$drawn" ;;
        *) grep -qxF -- "$1" <<<"$drawn" || grep -q "^$1 " <<<"$others" ;;
    esac
}
while read -r name drawing; do
    check "\"$name\" is a drawing under another name" yes "$(has "$drawing" && echo yes)"
done < <(printf '%s\n' "$others" "$signs")

# ---------------------------------------------------------------- what is asked for

# Names after "icon:", "name:" and the like, also one line further on
# ("name: x ? ... \n : ..."), and those that functions like volumeIcon() return
asked() {
    awk '
        FNR == 1 { if (line != "") print line; line = ""; inside = 0 }
        { sub(/^ *\/\/.*/, ""); sub(/ \/\/ .*/, "") }
        /^ *[?:] / { line = line " " $0; next }
        { if (line != "") print line; line = $0 }
        END { print line }' "$1" | grep -oE '\b(icon|endIcon|instead|name|fallback|fallbackIcon): [^,;{}]*'
    awk '
        /function [a-z]*[Ii]con\(/ || /property string [a-z]*[iI]con: \{/ { inside = 1; match($0, /^ */); indent = RLENGTH }
        inside && /return/ { sub(/.*return/, ""); print }
        inside && /^ *}/ { match($0, /^ */); if (RLENGTH == indent) inside = 0 }
        / icon = "/ { sub(/.* icon = /, ""); print }' "$1"
}
# Pictures, from the icon theme (KIcon's, or an entry with "appIcon: true")
pictures="accessories-calculator application-x-executable applications-development applications-education"
pictures+=" applications-games applications-graphics applications-internet applications-multimedia"
pictures+=" applications-office applications-science applications-system applications-utilities"
pictures+=" folder folder-root unknown user-home"
wanted=""
for file in "${files[@]}"; do
    # (the names in there are the shortcuts')
    [ "${file##*/}" != shell.qml ] || continue
    for name in $(asked "$file" | grep -oE '"[a-z][a-z0-9]*(-[a-z0-9]+)*-?"' | tr -d '"' | sort -u); do
        # (worked out as it is asked for: "battery-level-" + percent)
        case $name in *-) name+="0" ;; esac
        wanted+=$name$'\n'
        [[ " $pictures " != *" $name "* ]] || continue
        check "${file#"$here"/} asks for \"$name\"" there "$(has "$name" && echo there || echo missing)"
    done
done
check "the names were found" yes "$([ "$(sort -u <<<"$wanted" | wc -l)" -gt 80 ] && echo yes)"
for name in volume-level-0 wifi-off battery-charging keyboard-light pause-filled bell-off check; do
    check "also \"$name\"" 1 "$(sort -u <<<"$wanted" | grep -cxF -- "$name")"
done

meant=$(printf '%s\n' "$others" "$signs" | cut -d' ' -f2)
for name in $drawn; do
    check "\"$name\" is used" yes "$({ grep -qF -e "\"$name\"" -e "\"$name-filled\"" "${files[@]}" ||
        grep -qxF -- "$name" <<<"$meant"; } && echo yes || echo no)"
done

# ---------------------------------------------------------------- who made them

for words in "ISC License" "Lucide Icons and Contributors" "MIT License" "Cole Bemis" "https://lucide.dev"; do
    check "\"$words\" is with them" yes "$(grep -qF "$words" "$icons" && echo yes || echo no)"
done
for file in README.md quickshell/settings/AppearancePage.qml quickshell/settings/AboutPage.qml; do
    check "$file says where they are from" yes "$(grep -q Lucide "$here/$file" && echo yes || echo no)"
done

echo "$checks checks, $failed failed"
[ "$failed" = 0 ]
