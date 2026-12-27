#!/bin/bash
# Checks the capital letters in Kirkshell's words. On buttons, in menus and on
# pop-ups each word has one ("Clear All"), but for small ones ("Sort Icons by
# Name"). The names of settings read like a sentence ("Reduce transparency").
#   bash tests/words-test.sh

here=$(cd "$(dirname "$0")/.." && pwd)
mapfile -d '' -t files < <(find "$here/quickshell" "$here/share/sddm" -name '*.qml' -print0 | sort -z)
small=" a an and as at but by for from in of on or the to with "
# (what keeps its capitals in the middle of a sentence)
names="Show Desktop|Do Not Disturb|Desktop folder|Kirkshell|NumLock|USB|VPN|Wi-Fi"
checks=0
failed=0

fail() {
    failed=$((failed + 1))
    printf 'FAIL: "%s" (%s): %s\n' "$2" "${1#"$here"/}" "$3"
}

# title_case FILE TEXT, sentence_case FILE TEXT
title_case() {
    local word first=yes
    for word in $2; do
        case $word in
            [a-z]*) [ -z "$first" ] && [[ $small == *" $word "* ]] || fail "$1" "$2" "no capital on \"$word\"" ;;
        esac
        first=""
    done
}
sentence_case() {
    local word first=yes text
    text=$(sed -E "s/$names//g" <<<"$2")
    for word in $text; do
        case $word in
            [A-Z]*) [ -n "$first" ] || fail "$1" "$2" "a capital on \"$word\"" ;;
        esac
        first=""
    done
}

# texts FILE...: the words of buttons and menu entries and the titles of
# pop-ups ("title", a file and a text on a line, with tabs between them), and
# the names of settings ("sentence")
texts() {
    awk '
        # (what a text is compared with isn'"'"'t one of them: x === "failed")
        function show(kind, key,    line) {
            line = $0
            gsub(/[!=]== *"[^"]*"/, "", line)
            if (!sub(".*[ {]" key ": ", "", line)) return
            sub(/, [a-zA-Z]+: .*/, "", line)
            while (match(line, /"[^"]*"/)) {
                print kind "\t" FILENAME "\t" substr(line, RSTART + 1, RLENGTH - 2)
                line = substr(line, RSTART + RLENGTH)
            }
        }
        FNR == 1 { button = popup = 0 }
        /^ *\/\// { next }
        /(KButton|PillButton|TextButton|AccountPill) \{/ { button = 10 }
        /PopupHeader \{/ { popup = 4 }
        / text: / && (button > 0 || /icon: .*run: /) { show("title", "text"); button = 0 }
        / title: / && popup > 0 { show("title", "title"); popup = 0 }
        # (a page'"'"'s own title is its name)
        /^ +title: / && index($0, "title") > 8 && FILENAME ~ /\/settings\// { show("sentence", "title") }
        { button--; popup-- }' "${files[@]}"
}

while IFS=$'\t' read -r kind file text; do
    [ -n "$text" ] || continue
    checks=$((checks + 1))
    "${kind}_case" "$file" "$text"
done < <(texts)

[ "$checks" -gt 150 ] || fail tests/words-test.sh "$checks" "that is all that was found"

echo "$checks checks, $failed failed"
[ "$failed" = 0 ]
