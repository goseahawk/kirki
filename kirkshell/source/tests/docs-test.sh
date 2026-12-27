#!/bin/bash
# Checks the GitHub page and the pages in docs/: that every link goes to a file
# and a heading that are there, that every picture is used, and that the
# settings listed and the plugin's version are the ones Kirkshell has.
#   bash tests/docs-test.sh

cd "$(dirname "$0")/.." || exit 1
pages=(README.md docs/*.md)
checks=0
failed=0

check() {   # check NAME EXPECTED GOT
    checks=$((checks + 1))
    if [ "$2" != "$3" ]; then
        failed=$((failed + 1))
        printf 'FAIL: %s\n  expected: %s\n  got:      %s\n' "$1" "$2" "$3"
    fi
}

# anchors FILE: what GitHub calls its headings in links
anchors() {
    awk '/^```/ { code = !code } !code && sub(/^#+ +/, "") { print }' "$1" |
        sed -E 's/\]\([^)]*\)//g' | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9 _-]//g; s/ /-/g'
}

# links FILE: where they go, in Markdown and in HTML (not to other websites)
links() {
    awk '/^ *```/ { code = !code; next } !code' "$1" |
        grep -oE '\]\([^)]+\)|(href|src)="[^"]+"' | sed -E 's/^\]\(|^(href|src)="|[")]$//g' | grep -vE '^[a-z]+:'
}

for page in "${pages[@]}"; do
    while read -r link; do
        file=${link%%#*}
        if [ -n "$file" ]; then file=$(dirname "$page")/$file; else file=$page; fi
        check "$page: the file $link goes to" yes "$([ -e "$file" ] && echo yes || echo no)"
        [[ $link != *#* ]] || check "$page: the heading $link goes to" 1 "$(anchors "$file" | grep -cxF -- "${link#*#}")"
    done < <(links "$page")
done
check "there are links" yes "$([ "$checks" -gt 60 ] && echo yes || echo "only $checks checks")"

# --- each page and picture can be found from the front page
for file in docs/*.md docs/pictures/*; do
    check "$file is on the front page" yes "$(links README.md | grep -q "^$file" && echo yes || echo no)"
done
check "every picture says what is on it" "$(grep -c '<img ' README.md)" "$(grep -c '<img .*alt="[^"]\{20,\}"' README.md)"

# --- the settings file (what the shell only keeps for itself is left out)
own=" settingsVersion "
has=$(sed -n '/JsonAdapter/,/^        }/p' quickshell/common/Settings.qml | sed -nE 's/^ *property [a-z<>]+ ([a-zA-Z]+):.*/\1/p')
listed=$(sed -nE 's/^\| (`[^|]*)\|.*/\1/p' docs/settings.md | grep -oE '`[a-zA-Z]+`' | tr -d '`')
for name in $has; do
    [[ $own == *" $name "* ]] || check "$name is in docs/settings.md" 1 "$(grep -cxF -- "$name" <<<"$listed")"
done
for name in $listed; do
    [[ $has == *$name* ]] || check "$name is a setting" yes no
done
check "the settings were found" yes "$([ "$(wc -w <<<"$has")" -gt 25 ] && echo yes || echo no)"

# --- the version that the help page says to look for
version=$(sed -nE 's/^ *"Kirkshell", "([0-9.]+)".*/\1/p' plugins/minimize/*.cpp)
check "the minimize plugin's version in docs/help.md" "version ${version:-?};" \
    "$(tr -s ' \n' ' ' <docs/help.md | grep -oE 'kirkshell-minimize with version [0-9.]+;' | cut -d' ' -f3-)"

echo "$checks checks, $failed failed"
[ "$failed" = 0 ]
