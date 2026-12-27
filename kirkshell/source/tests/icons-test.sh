#!/bin/bash
# Tests for bin/kirkshell-icons (getting the Conflux icons, and an icon theme
# with folders in the accent color), with a small pretend Conflux and Breeze
# in a folder of its own.
#   bash tests/icons-test.sh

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

exists() { if [ -e "$1" ]; then echo yes; else echo no; fi; }
svg() { mkdir -p "${1%/*}" && printf '<svg viewBox="0 0 64 64" xmlns="http://www.w3.org/2000/svg">\n%s\n</svg>\n' "$2" >"$1"; }

# ---------------------------------------------------------------- pretend Conflux

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
repo="$tmp/conflux repo"
folder='<path fill="#60c0f0"/>'
older='<image href="data:shadow"/><path fill="#aa5adc" d="old"/><rect fill="url(#a)"/><path d="mark"/>'
mkdir -p "$repo" && cd "$repo" || exit 1
echo "GPL" >LICENSE
echo "Made from others" >CREDITS.md
echo "Conflux" >README.md
echo "exit 1" >places-update.sh
svg places/scalable/folder.svg "$folder"
svg places/scalable/purple-folder.svg '<path fill="#AA5ADC" d="new"/><path fill="#e791f3"/>'
svg places/scalable/folder-music.svg "$folder<path d=\"note\"/>"
svg places/scalable/purple-folder-music.svg "$older"
svg places/scalable/folder-odd.svg '<path class="ColorScheme-Highlight" fill="currentColor"/><path fill="#60c0f0"/>'
svg places/scalable/folder-recent.svg "$folder"
svg places/scalable/purple-folder-recent.svg '<path fill="#aa5adc" d="recent"/>'
svg places/scalable/network-server.svg '<path fill="#123456"/>'
ln -s folder.svg places/scalable/inode-directory.svg
ln -s inode-directory.svg places/scalable/folder-again.svg
svg apps/scalable/dolphin.svg '<path fill="#66C8FF"/><path fill="#1e7dde"/>'
svg apps/scalable/system-file-manager.svg '<path fill="#66c8ff"/>'
ln -s dolphin.svg apps/scalable/org.kde.dolphin.svg
ln -s system-file-manager.svg apps/scalable/files.svg
svg apps/scalable/chrome.svg '<path d="chrome"/>'
svg apps/scalable/vlc.svg '<clipPath id="a" style="x"><path d="cone"/></clipPath><g clip-path="url(#a)"/>'
svg apps/scalable/update.sh ''
svg devices/scalable/printer.svg '<path d="printer"/>'
svg mimes/scalable/text-plain.svg '<path d="text"/>'
svg emblems/16/emblem-new.svg '<path d="new"/>'
svg emblems/16/rating.svg '<path d="star"/>'
ln -s rating.svg emblems/16/emblem-favorite.svg
svg emblems/22/emblem-favorite.svg '<path d="heart"/>'
svg status/16/dialog-error.svg '<path d="error"/>'
git init -q && git add -A && git -c user.name=Test -c user.email=test@example.com commit -qm "Icons" || exit 1

# ---------------------------------------------------------------- pretend Breeze

for theme in breeze breeze-dark; do
    b=$tmp/system/$theme
    svg "$b/actions/16/edit-copy.svg" "<path d=\"$theme copy\"/>"
    svg "$b/actions/16/dialog-scripts.svg" "<path d=\"$theme prompt\"/>"
    svg "$b/actions/22/checkmark.svg" "<path d=\"$theme check\"/>"
    svg "$b/actions/16/window-minimize-symbolic.svg" "<path d=\"$theme arrow\"/>"
    svg "$b/devices/16/printer.svg" "<path d=\"$theme printer\"/>"
    svg "$b/devices/16/scanner.svg" "<path d=\"$theme scanner\"/>"
    svg "$b/places/22/folder.svg" "<path d=\"$theme folder\"/>"
    svg "$b/places/22/folder-new.svg" "<path d=\"$theme new folder\"/>"
    svg "$b/mimetypes/16/text-plain.svg" "<path d=\"$theme text\"/>"
    ln -s 16 "$b/devices/16@2x"
    cat >"$b/index.theme" <<END
[Icon Theme]
Name=$theme
Inherits=hicolor
KDE-Extensions=.svg
ToolbarDefault=22
Directories=actions/16,actions/22,devices/16,places/22,mimetypes/16
ScaledDirectories=devices/16@2x

# a note
[actions/16]
Size=16
Type=Fixed

[actions/22]
Size=22
Type=Fixed

[devices/16]
Size=16
Type=Fixed

[places/22]
Size=22
Type=Fixed

[mimetypes/16]
Size=16
Type=Fixed

[devices/16@2x]
Size=16
Scale=2
Type=Fixed
END
done

# ---------------------------------------------------------------- the tests

# the Kirkus icons: Breeze with the bird as the start icon
svg "$tmp/a home #1/icons/kirkus/places/scalable/start-here-kde.svg" '<path d="bird"/>'
svg "$tmp/system/kirkus-light/places/scalable/start-here-kde.svg" '<path d="dark bird"/>'

# (a name with a space and more)
export XDG_DATA_HOME="$tmp/a home #1" KIRKSHELL_BREEZE=$tmp/system
export KIRKSHELL_CONFLUX_REPO="file://$repo" KIRKSHELL_CONFLUX_COMMIT
KIRKSHELL_CONFLUX_COMMIT=$(git rev-parse HEAD)
icons=$XDG_DATA_HOME/icons
base=$icons/Conflux-Kirkshell
run() { "$here/bin/kirkshell-icons" "$@" 2>/dev/null; }

check "no icons yet: there is no theme" "1 " "$(run theme dark 155,110,243; echo "$? ")"
cd "$tmp" || exit 1
KIRKSHELL_CONFLUX_REPO="file://$tmp/not there" run get
check "no connection: it says so" 1 $?
check "and leaves nothing behind" kirkus "$(ls -A "$icons")"
mkdir "$tmp/bin"
printf '#!/bin/sh\n[ "$3" = fetch ] || exec /usr/bin/git "$@"\necho "$GIT_TERMINAL_PROMPT $GIT_ASKPASS" >"%s"\nexit 128\n' "$tmp/asked" >"$tmp/bin/git"
chmod +x "$tmp/bin/git"
PATH="$tmp/bin:$PATH" run get
check "it never asks for a password" "0 true" "$(cat "$tmp/asked")"

# (one that was stopped halfway)
mkdir -p "$icons/.conflux-new/git/objects" "$icons/.conflux-new/theme/places/scalable"
echo half >"$icons/.conflux-new/theme/places/scalable/folder.svg"
run get
check "getting them works" 0 $?
check "with the license and the credits" "GPL Made from others Conflux" "$(cat "$base/LICENSE" "$base/CREDITS.md" "$base/README.md" | tr '\n' ' ' | sed 's/ $//')"
check "and a note about who made them and what was changed" "1 1" \
    "$(grep -c "by MoshiurRahmanAdib, as of commit $KIRKSHELL_CONFLUX_COMMIT" "$base/KIRKSHELL.txt") $(grep -c "and changed it:" "$base/KIRKSHELL.txt")"
check "none of the scripts" "" "$(find "$base" -name '*.sh')"
check "no stars for ratings" no "$(exists "$base/emblems/16/rating.svg")"
check "a favorite is a heart in every size" "heart" "$(sed -n 's/.*d="\([^"]*\)".*/\1/p' "$base/emblems/16/emblem-favorite.svg")"
check "nothing else left there" "Conflux-Kirkshell kirkus" "$(ls -A "$icons" | tr '\n' ' ' | sed 's/ $//')"
check "an app's icon under its other name" yes "$(exists "$base/apps/scalable/google-chrome.svg")"
check "clip paths are masks" "0 1 1" "$(grep -c clipPath "$base/apps/scalable/vlc.svg") $(grep -c '<mask id="a"><g fill="#fff"><path d="cone"/></g></mask>' "$base/apps/scalable/vlc.svg") $(grep -c 'mask="url(#a)"' "$base/apps/scalable/vlc.svg")"
check "the folders' names" "dolphin files folder folder-again folder-music folder-odd folder-open-recent folder-recent inode-directory org.kde.dolphin system-file-manager" \
    "$(LC_ALL=C sort "$base/folders.list" | tr '\n' ' ' | sed 's/ $//')"
check "an older folder is drawn like the new one, with its mark" "0 1 1" \
    "$(grep -c '<image' "$base/folders/folder-music.svg") $(grep -c 'd="new"' "$base/folders/folder-music.svg") $(grep -c 'd="mark"' "$base/folders/folder-music.svg")"
check "a folder only there in light blue" "0 2" "$(grep -c "60c0f0\|currentColor\|class=" "$base/folders/folder-odd.svg") $(grep -o "#aa5adc" "$base/folders/folder-odd.svg" | wc -l)"

touch -d @1000000000 "$base/apps/scalable/chrome.svg"
KIRKSHELL_CONFLUX_REPO="file://$tmp/not there" run get
check "the second time there is nothing to do" "0 1000000000" "$? $(stat -c %Y "$base/apps/scalable/chrome.svg")"
KIRKSHELL_CONFLUX_REPO="file://$tmp/not there" KIRKSHELL_CONFLUX_COMMIT=0123456789012345678901234567890123456789 run get
check "a newer version, with no connection: the old one stays" "1 1000000000" "$? $(stat -c %Y "$base/apps/scalable/chrome.svg")"

dark=$(run theme dark 155,110,243)
check "a theme for dark mode and purple" "0 Conflux-Kirkshell-Dark-9b6ef3" "$? $dark"
light=$(run theme light '#9B6EF3')
check "and one for light mode" "0 Conflux-Kirkshell-Light-9b6ef3" "$? $light"
check "for windows of a dark color" "$dark" "$(run theme 31,32,37 155,110,243)"
check "and of a light one" "$light" "$(run theme '#f3efe6' 155,110,243)"
theme=$icons/$dark
check "folders are in the accent color" "1 0" "$(grep -c '#9b6ef3' "$theme/places/scalable/folder.svg") $(grep -ci 'aa5adc\|60c0f0' "$theme/places/scalable/folder.svg")"
check "also under another name" "#9b6ef3" "$(grep -o '#9b6ef3' "$theme/places/scalable/folder-again.svg" | head -1)"
check "the file manager's icon too" "0 #b796f6 #8e65df" "$(grep -ci '66c8ff\|1e7dde' "$theme/places/scalable/dolphin.svg") $(grep -o '#[0-9a-f]*' "$theme/places/scalable/dolphin.svg" | tr '\n' ' ' | sed 's/ $//')"
check "what isn't a folder stays as it is" "#123456" "$(grep -o '#123456' "$theme/places/scalable/network-server.svg")"
check "buttons' line icons are Breeze's, for dark mode" "breeze-dark check" "$(sed -n 's/.*d="\([^"]*\)".*/\1/p' "$theme/actions/22/checkmark.svg")"
check "and light mode" "breeze check" "$(sed -n 's/.*d="\([^"]*\)".*/\1/p' "$icons/$light/actions/22/checkmark.svg")"
check "a line icon under another name, in menus" "breeze-dark prompt" "$(sed -n 's/.*d="\([^"]*\)".*/\1/p' "$theme/actions/16/utilities-terminal.svg")"
check "window buttons have Kirkshell's signs, for dark and light mode" "#fcfcfc #232629" \
    "$(grep -o '#[0-9a-f]\{6\}' "$theme/signs/16/window-minimize-symbolic.svg") $(grep -o '#[0-9a-f]\{6\}' "$icons/$light/signs/16/window-minimize-symbolic.svg")"
check "in each size" "3 3 3" "$(for size in 16 22 24; do find "$theme/signs/$size" -name 'window-*-symbolic.svg' | wc -l; done | tr '\n' ' ' | sed 's/ $//')"
sign() { cat "$theme/signs/22/window-$1.svg"; }
check "the maximize button keeps its sign" "$(sign maximize-symbolic)" "$(sign restore-symbolic)"
check "which menus have too" "$(sign maximize-symbolic)" "$(sign maximize)"
check "and another one for going back" other "$([ "$(sign restore)" = "$(sign maximize)" ] || echo other)"
check "Breeze's icons that Conflux doesn't have" "yes yes yes" "$(exists "$theme/z-breeze/devices/16/scanner.svg") $(exists "$theme/z-breeze/places/22/folder-new.svg") $(exists "$theme/z-breeze/actions/16/edit-copy.svg")"
check "but none that it has" "no no no" "$(exists "$theme/z-breeze/devices/16/printer.svg") $(exists "$theme/z-breeze/places/22/folder.svg") $(exists "$theme/z-breeze/mimetypes/16/text-plain.svg")"
check "the bird is still the start icon, for dark and light mode" "bird dark bird" \
    "$(sed -n 's/.*d="\([^"]*\)".*/\1/p' "$theme/places/scalable/start-here-kde.svg") $(sed -n 's/.*d="\([^"]*\)".*/\1/p' "$icons/$light/places/scalable/start-here-kde.svg")"
check "Breeze's folder for sharp screens" yes "$(exists "$theme/z-breeze/devices/16@2x/scanner.svg")"
check "no broken links" "" "$(find "$theme" "$base" -xtype l)"

# index.theme: every folder in the lists has a section, and is there
index=$theme/index.theme
listed=$(sed -nE 's/^(Scaled)?Directories=//p' "$index" | tr ',' '\n' | sort)
check "a section for each folder in the lists" "$listed" "$(sed -n 's/^\[\(.*\)\]$/\1/p' "$index" | grep -v '^Icon Theme$' | sort)"
check "none twice" "" "$(uniq -d <<<"$listed")"
check "Breeze's are all in there" 6 "$(grep -c '^z-breeze/' <<<"$listed")"
# (of the folders for just the size it wants, GTK 3 takes the last one, GTK 4
# and KDE's apps take the first)
of() { sed -n "s/^$1=//p" "$index" | tr ',' '\n' | grep "/$2\$" | sed -n "$3"; }
check "the window signs come before Breeze's" "signs/16 signs/22 signs@2x/16" "$(of Directories 16 1p) $(of Directories 22 1p) $(of ScaledDirectories 16 1p)"
check "and after them" "z-signs/16 z-signs/22 z-signs@3x/16" "$(of Directories 16 '$p') $(of Directories 22 '$p') $(of ScaledDirectories 16 '$p')"
check "in folders for one size, as Breeze's are" "Fixed Fixed" \
    "$(for name in signs/16 z-signs@3x/16; do sed -n "/^\[${name/\//\\/}\]/,/^\$/s/^Type=//p" "$index"; done | tr '\n' ' ' | sed 's/ $//')"
check "it takes the rest from Breeze Dark" "Inherits=breeze-dark,hicolor" "$(grep '^Inherits=' "$index")"
check "apps' lists of icon themes don't show it" "Hidden=true" "$(grep '^Hidden=' "$index")"
check "it names Conflux's author" 1 "$(grep -c '^Comment=.*MoshiurRahmanAdib' "$index")"

touch -d @1000000000 "$theme/index.theme"
check "the same colors again: nothing new is made" "$dark 1000000000" "$(run theme dark '#9b6ef3') $(stat -c %Y "$theme/index.theme")"
svg "$tmp/system/breeze-dark/actions/16/brand-new.svg" ''
touch -d @1100000000 "$tmp/system/breeze-dark/index.theme"
check "Breeze was updated: it is made again" "$dark no" "$(run theme dark '#9b6ef3') $([ "$(stat -c %Y "$theme/index.theme")" = 1000000000 ] && echo yes || echo no)"

# (from a version of Kirkshell that made other themes of the same Conflux)
echo "$KIRKSHELL_CONFLUX_COMMIT 1 1100000000" >"$theme/.kirkshell"
touch -d @1000000000 "$theme/index.theme"
check "Kirkshell was updated: it is made again, with nothing to download" "$dark no" \
    "$(KIRKSHELL_CONFLUX_REPO="file://$tmp/not there" run theme dark '#9b6ef3') $([ "$(stat -c %Y "$theme/index.theme")" = 1000000000 ] && echo yes || echo no)"

for arguments in "dark purple" "dim 1,2,3" "dark 1,2,300" "dark" ""; do
    # shellcheck disable=SC2086
    check "\"$arguments\" is not a color and a mode" "2 " "$(run theme $arguments; echo "$? ")"
done
check "no command" 2 "$(run; echo $?)"

# (the ones used longest ago go, so that they don't pile up)
for i in 1 2 3 4 5 6; do
    find "$icons" -name .kirkshell -path '*-Kirkshell-*' -exec touch -d "@$((1200000000 + i))" {} + 2>/dev/null
    [ $i != 1 ] || touch -d @1190000000 "$icons/$light/.kirkshell"
    [ $i = 1 ] || [ -e "$icons/$dark" ] && run theme dark "#00000$i" >/dev/null
done
check "six stay" 6 "$(find "$icons" -maxdepth 1 -name 'Conflux-Kirkshell-*' | wc -l)"
check "the newest is there" yes "$(exists "$icons/Conflux-Kirkshell-Dark-000006")"
check "nothing is left behind" "" "$(find "$icons" -maxdepth 1 -name '.*')"

# two at once: the installer, and the shell
mkdir -p "$tmp/second"
export XDG_DATA_HOME=$tmp/second
for i in 1 2 3; do run get & done
wait
for i in 1 2 3; do
    run theme dark "#11111$i" >/dev/null &
    run theme light "#11111$i" >/dev/null &
done
wait
check "several at once: all are there" 7 "$(find "$tmp/second/icons" -maxdepth 1 -name 'Conflux-*' | wc -l)"
check "and whole" "" "$(find "$tmp/second/icons" -xtype l)"

echo "$checks checks, $failed failed"
[ "$failed" = 0 ]
