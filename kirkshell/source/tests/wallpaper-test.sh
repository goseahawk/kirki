#!/bin/bash
# Tests for bin/kirkshell-wallpaper (which picture is the wallpaper, and
# Kirkus's one in light colors), with a home folder of its own.
#   bash tests/wallpaper-test.sh
# shellcheck disable=SC2088 # (~ stands for that folder in what is compared)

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

home="$tmp/my home"
data=$home/.local/share
cache=$home/.cache/kirkshell
wallpaper() {   # wallpaper MODE SIZE [PICTURE]: both lines, with the home folder as ~
    env -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_CACHE_HOME HOME="$home" "$here/bin/kirkshell-wallpaper" "$@" |
        sed "s|^$home|~|" | paste -sd'|'
}
mkdir -p "$home"
# (one in /usr/share would be found too)
[ -d /usr/share/wallpapers/kirkus ] || check "nothing there" "" "$(wallpaper dark 1440x900)"

# ---------------------------------------------------------------- Kirkus's

kirkus=$data/wallpapers/kirkus/contents
mkdir -p "$kirkus/images" "$kirkus/images_dark"
draw() {   # draw BACKGROUND BIRD
    printf '<svg xmlns="http://www.w3.org/2000/svg" width="2880" height="1800">\n<rect width="2880" height="1800" fill="#%s"/>\n<path fill="#%s" d="M9 9h9v9z"/><circle fill="#%s" r="3"/>\n</svg>\n' "$1" "$2" "$1"
}
draw 2e2f34 3b3c40 >"$kirkus/images/2880x1800.svg"
draw 16171b 222327 >"$kirkus/images_dark/2880x1800.svg"
own="~/.local/share/wallpapers/kirkus/contents"
dark=$own/images_dark/2880x1800.svg

check "dark mode" "$dark|$dark" "$(wallpaper dark 1440x900)"
check "no copy for that" no "$([ -e "$cache" ] && echo yes || echo no)"
check "light mode: a light copy, and the dark one" "~/.cache/kirkshell/kirkus-light.svg|$dark" "$(wallpaper light 1440x900)"
check "the copy has light colors, and is the same otherwise" "$(draw ddd6c9 e6e0d5)" "$(cat "$cache/kirkus-light.svg")"
check "the installed one is as it was" "$(draw 2e2f34 3b3c40)" "$(cat "$kirkus/images/2880x1800.svg")"

before=$(stat -c '%i %Y' "$cache/kirkus-light.svg")
wallpaper light 1440x900 >/dev/null
check "it is made once" "$before" "$(stat -c '%i %Y' "$cache/kirkus-light.svg")"
draw 2e2f34 3b3c40 | sed 's/h9v9z/h8v8z/' >"$kirkus/images/2880x1800.svg"
wallpaper light 1440x900 >/dev/null
check "and again when the drawing changes" "$(draw ddd6c9 e6e0d5 | sed 's/h9v9z/h8v8z/')" "$(cat "$cache/kirkus-light.svg")"

# (several screens ask at once)
echo old >"$cache/kirkus-light.svg"
for i in 1 2 3 4; do wallpaper light 1440x900 >"$tmp/at-once-$i" & done
wait
check "at once: all get it" 1 "$(sort -u "$tmp"/at-once-* | wc -l)"
check "at once: it is whole" "$(draw ddd6c9 e6e0d5 | sed 's/h9v9z/h8v8z/')" "$(cat "$cache/kirkus-light.svg")"
check "at once: nothing is left behind" "kirkus-light.svg" "$(ls "$cache")"

draw 101010 3b3c40 >"$kirkus/images/2880x1800.svg"
check "a drawing in other colors stays as it is" "$own/images/2880x1800.svg|$dark" "$(wallpaper light 1440x900)"
draw 2e2f34 3b3c40 >"$kirkus/images/2880x1800.svg"
echo "a file" >"$tmp/no-folder"
check "no room for a copy: the picture itself" "$home/${own#"~/"}/images/2880x1800.svg" \
    "$(HOME=$home XDG_CACHE_HOME=$tmp/no-folder XDG_DATA_HOME=$data XDG_CONFIG_HOME=$home/.config "$here/bin/kirkshell-wallpaper" light 1440x900 2>&1 | head -n 1)"

# ---------------------------------------------------------------- picked

mkdir -p "$home/Pictures"
echo picture >"$home/Pictures/my beach.jpg"
beach="~/Pictures/my beach.jpg"
for mode in dark light; do
    check "a picture ($mode)" "$beach|$beach" "$(wallpaper "$mode" 1440x900 "$home/Pictures/my beach.jpg")"
done
check "written with a ~" "$beach|$beach" "$(wallpaper light 1440x900 "$beach")"
check "written as an address" "$beach|$beach" "$(wallpaper light 1440x900 "file://$home/Pictures/my beach.jpg")"
check "one that is gone: the default" "$dark|$dark" "$(wallpaper dark 1440x900 "$home/Pictures/gone.jpg")"

# (a KDE wallpaper, in several sizes and shapes, without a dark version)
mkdir -p "$data/wallpapers/Lake/contents/images"
for size in 1080x1920 1280x800 1440x2960 1440x900 1920x1080 2560x1440 2560x1600 5120x2880 screenshot; do
    echo "$size" >"$data/wallpapers/Lake/contents/images/$size.png"
done
lake="~/.local/share/wallpapers/Lake/contents/images"
fits() {   # fits SCREEN PICTURE
    check "a folder, on a $1 screen" "$lake/$2.png|$lake/$2.png" "$(wallpaper light "$1" "$data/wallpapers/Lake/")"
}
fits 1440x900 1440x900
fits 2880x1800 2560x1600
fits 1920x1080 1920x1080
fits 2048x1152 1920x1080
fits 2300x1294 2560x1440
fits 3840x2160 5120x2880
fits 1080x1920 1080x1920
fits 7680x4320 5120x2880
fits "" 1920x1080
fits nonsense 1920x1080
mkdir -p "$data/wallpapers/Lake/contents/images_dark"
echo night >"$data/wallpapers/Lake/contents/images_dark/1920x1080.png"
night="~/.local/share/wallpapers/Lake/contents/images_dark/1920x1080.png"
check "with a dark version, in light mode" "$lake/1920x1080.png|$night" "$(wallpaper light 1920x1080 "$data/wallpapers/Lake")"
check "and in dark mode" "$night|$night" "$(wallpaper dark 1920x1080 "$data/wallpapers/Lake")"

# (picked in Plasma, from before)
mkdir -p "$home/.config"
cat >"$home/.config/plasma-org.kde.plasma.desktop-appletsrc" <<END
[Containments][1]
wallpaperplugin=org.kde.image

[Containments][1][Wallpaper][org.kde.color][General]
Image=file:///not/this/one

[Containments][1][Wallpaper][org.kde.image][General]
Image=file://$data/wallpapers/Lake/
SlidePaths=/usr/share/wallpapers/
END
check "the one from Plasma" "$night|$night" "$(wallpaper dark 1920x1080)"
check "one picked in Kirkshell comes first" "$beach|$beach" "$(wallpaper dark 1920x1080 "$beach")"
sed -i "s|^Image=file://.*Lake/|Image=file://$data/wallpapers/kirkus/|" "$home/.config/plasma-org.kde.plasma.desktop-appletsrc"
check "Kirkus's, picked in Plasma: light in light mode" "~/.cache/kirkshell/kirkus-light.svg|$dark" "$(wallpaper light 1920x1080)"

echo "$checks checks, $failed failed"
[ "$failed" = 0 ]
