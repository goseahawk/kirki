# shellcheck shell=bash
# shellcheck disable=SC2154  # ("here", from run.sh)
# Takes the pictures on the GitHub page, in Kirkshell's own colors: a script
# for run.sh, once for dark mode and once for light:
#
#   export LIKE=~ SIZE=2880x1800 SCALE=2 NOSHELL=1 OUT=/tmp/pictures
#   bash tests/session/run.sh tests/session/pictures.sh
#   MODE=light bash tests/session/run.sh tests/session/pictures.sh
#   mv -f /tmp/pictures/*.webp docs/pictures/
#
# The files in them are made up, but the name, networks and battery are this
# computer's own: look at the pictures before you share them. Besides the apps
# Kirkshell installs, they need Firefox (its icon), GNOME Calculator, fastfetch
# and ImageMagick (with libwebp).
#
#   SCENES="desktop lock-screen"   only some of them (all, unless set)
#   PAGE=displays                  the page shown of Kirkshell Settings

MODE=${MODE:-dark}
if [ "$MODE" = light ]; then
    SCENES=${SCENES:-light-mode} scheme=KirkusLight accent=61,143,233
else
    SCENES=${SCENES:-desktop launcher quick-settings settings lock-screen overview} scheme=KirkusDark accent=155,110,243
fi

# The clock says 10:09 in all of them: it is 10:08:50 now, and the first picture
# takes longer than 10 seconds
ahead=$(((10#$(date -u +%H) * 3600 + 10#$(date -u +%M) * 60 + 10#$(date -u +%S) - 36530 + 86400) % 86400))
export TZ="Pictures+$((ahead / 3600)):$((ahead / 60 % 60)):$((ahead % 60))"

# ------------------------------------------------------- the look, and some files

file=$HOME/.local/share/color-schemes/$scheme.colors
[ -e "$file" ] || file=/usr/share/color-schemes/$scheme.colors
QT_QPA_PLATFORM=offscreen QML_XHR_ALLOW_FILE_READ=1 QML_XHR_ALLOW_FILE_WRITE=1 /usr/lib/qt6/bin/qml --apptype core \
    "$here/share/kirkshell-colors.qml" -- ~/.config/kdeglobals "$file" "$(sha1sum <"$file" | cut -d' ' -f1)" "$accent" ~/colors &&
    mv -f ~/colors ~/.config/kdeglobals
kwriteconfig6 --file kdeglobals --group General --key ColorScheme "$scheme"
kwriteconfig6 --file kdeglobals --group General --key AccentColor "$accent"
gsettings set org.gnome.desktop.interface color-scheme "prefer-$MODE"
hyprctl reload >/dev/null   # (the title bars)
# (Kate without the bar with the folders a file is in, which are this session's,
# and without its part for language servers: it flashes a button when one isn't
# installed)
kwriteconfig6 --file katerc --group General --key "Show Url Nav Bar" false
mkdir -p ~/.local/share/kate
kwriteconfig6 --file ~/.local/share/kate/anonymous.katesession --group "Kate Plugins" --key lspclientplugin --type bool false

mkdir -p ~/Desktop ~/Documents ~/Downloads ~/Music ~/Pictures/{Camera,Screenshots,Wallpapers} ~/Videos ~/.local/share/applications
bash "$here/tests/session/scenery.sh" ~/Pictures
cp ~/Pictures/{Aurora,Coast,Dunes}.png ~/Pictures/Camera/
cp ~/Pictures/{Fjord,Forest}.png ~/Pictures/Wallpapers/
cat >~/Documents/"Trip notes.md" <<'EOF'
# Lofoten, in June

- Night train to Bodø, then the ferry
- Bikes for three days, from Svolvær
- Rain jackets. *Always* rain jackets

## To book

1. The cabin in **Reine**
2. Kayaks, for the calm day
EOF
touch ~/Documents/{Budget.ods,Letter.pdf}
sed "s|@KIRKSHELL@|$here|" "$here/share/kirkshell-settings.desktop" >~/.local/share/applications/kirkshell-settings.desktop
cat >~/.config/kirkshell/settings.json <<'EOF'
{ "settingsVersion": 3, "clockFormat": "12h",
  "pinned": ["org.kde.dolphin.desktop", "firefox.desktop", "org.kde.konsole.desktop", "org.kde.kate.desktop", "kirkshell-settings.desktop"],
  "favorites": ["firefox.desktop", "org.kde.dolphin.desktop", "org.kde.konsole.desktop", "org.kde.kate.desktop", "org.kde.gwenview.desktop", "kirkshell-settings.desktop"] }
EOF
{
    echo '<xbel version="1.0" xmlns:bookmark="http://www.freedesktop.org/standards/desktop-bookmarks" xmlns:mime="http://www.freedesktop.org/standards/shared-mime-info">'
    ago=0
    while IFS='|' read -r name type; do
        time=$(date -u -d "$ago minutes ago" +%FT%TZ) ago=$((ago + 10))
        printf '<bookmark href="file://%s" added="%s" modified="%s" visited="%s"><info><metadata owner="http://freedesktop.org"><mime:mime-type type="%s"/><bookmark:applications><bookmark:application name="kate" exec="kate %%u" modified="%s" count="1"/></bookmark:applications></metadata></info></bookmark>\n' \
            "$HOME/${name// /%20}" "$time" "$time" "$time" "$type" "$time"
    done <<'EOF'
Documents/Trip notes.md|text/markdown
Documents/Budget.ods|application/vnd.oasis.opendocument.spreadsheet
Pictures/Sunrise.png|image/png
Documents/Letter.pdf|application/pdf
EOF
    echo '</xbel>'
} >~/.local/share/recently-used.xbel

# The terminal: a short prompt, and what fastfetch says about the computer
cat >~/fastfetch.jsonc <<'EOF'
{ "logo": { "source": "arch", "color": { "1": "38;2;155;110;243", "2": "38;2;155;110;243" }, "padding": { "left": 2, "right": 4 } },
  "display": { "separator": "  ", "color": { "keys": "38;2;178;148;247" } },
  "modules": ["break", "break", "break", "break",
    { "type": "os", "key": "System  ", "format": "{name}" },
    { "type": "wm", "key": "Windows ", "format": "{pretty-name} {version}" },
    { "type": "packages", "key": "Packages", "format": "{all}" },
    { "type": "terminal", "key": "Terminal", "format": "{pretty-name}" },
    { "type": "shell", "key": "Shell   ", "format": "{pretty-name} {version}" },
    { "type": "display", "key": "Screen  ", "format": "{scaled-width} × {scaled-height} at {scale-factor}x" },
    "break", { "type": "colors", "symbol": "circle" }] }
EOF
cat >~/.bashrc <<EOF
PS1='\[\e[38;2;178;148;247m\]\W\[\e[0m\] \$ '
printf '\e[38;2;178;148;247m~\e[0m \$ fastfetch\n'
fastfetch -c "$HOME/fastfetch.jsonc"
EOF

# ----------------------------------------------------------------- the desktop

app pipewire; sleep 0.3
app wireplumber
app pipewire-pulse
wait_for 6 pactl info
pactl load-module module-null-sink media.class=Audio/Sink sink_name=speakers sink_properties=device.description=Speakers >/dev/null
pactl set-default-sink speakers
"$here/bin/kirkshell-gtk" on
app wl-paste --type text --watch cliphist store
app qs -p "$here/quickshell"
answers() { qs ipc -p "$here/quickshell" show | grep -q target; }
wait_for 20 answers || echo "The shell didn't start: see $OUT/apps.log" >&2
# (apps opened before the shell has written their colors have others)
wait_for 10 grep -q "^color_scheme_path=$HOME/" ~/.config/qt6ct/qt6ct.conf
sleep 1

windows() {   # windows NAME: the ones with this in their name or title
    hyprctl -j clients | python3 -c '
import json, sys
for c in json.load(sys.stdin):
    if c["mapped"] and sys.argv[1].lower() in (c["class"] + " " + c["title"]).lower(): print(c["address"])' "$1"
}
there() { [ -n "$(windows "$1")" ]; }
place() {   # place NAME X Y WIDTH HEIGHT: what is in the window (its title bar is above that)
    local window
    wait_for 15 there "$1" || { echo "No window: $1" >&2; return; }
    sleep 1
    window=$(windows "$1" | tail -1)
    hyprctl dispatch "hl.dsp.window.resize({ x = $4, y = $5, window = 'address:$window' })" >/dev/null
    hyprctl dispatch "hl.dsp.window.move({ x = $2, y = $3, window = 'address:$window' })" >/dev/null
}
focus() {   # focus NAME (with the mouse pointer out of the way)
    hyprctl dispatch "hl.dsp.focus({ window = 'address:$(windows "$1" | tail -1)' })" >/dev/null
    hyprctl dispatch "hl.dsp.cursor.move({ x = 1439, y = 899 })" >/dev/null
    sleep 1.5
}

# picture NAME [PART]: with round corners and a thin edge, for a web page
# (PART is WIDTHxHEIGHT+X+Y of the 1440x900 there are; everything unless given.
# -alpha set: without it the corners are black instead of see-through)
picture() {
    local w h x y scale=${SCALE:-1} width=1600 height=1000 round=22
    [ "$1" != desktop ] || width=2000 height=1250 round=28
    IFS='x+' read -r w h x y <<<"${2:-1440x900+0+0}"
    shot "$1"
    magick "$OUT/$1.png" -crop "$((w * scale))x$((h * scale))+$((x * scale))+$((y * scale))" +repage -resize "${width}x$height!" -alpha set \
        \( -size "${width}x$height" xc:none -fill white -draw "roundrectangle 0,0 $((width - 1)),$((height - 1)) $round,$round" \) \
        -compose DstIn -composite -compose Over -fill none -stroke '#80808066' -strokewidth 2 \
        -draw "roundrectangle 1,1 $((width - 2)),$((height - 2)) $((round - 1)),$((round - 1))" \
        -strip -quality 88 -define webp:method=6 "$OUT/$1.webp"
}

if [[ " $SCENES " =~ \ (desktop|launcher|quick-settings|overview|light-mode)\  ]]; then
    app dolphin --new-window ~/Pictures
    place dolphin 64 92 812 506
    if [ "$MODE" = light ]; then
        app kate ~/Documents/"Trip notes.md"
        place kate 628 372 752 420
        top=kate
    else
        (cd ~ && app konsole)
        place konsole 742 402 616 390
        top=konsole
    fi
    sleep 8   # (Dolphin's pictures)
    focus $top
fi
for scene in $SCENES; do
    case $scene in
        desktop | light-mode) picture $scene ;;
        launcher)
            ipc shell launcher; sleep 2
            picture launcher 1200x750+0+150
            ipc shell closePopups; sleep 0.8 ;;
        quick-settings)
            pactl set-sink-volume speakers 62%
            ipc shell toggle quick; sleep 2
            picture quick-settings 864x540+576+360
            ipc shell closePopups; sleep 0.8 ;;
        settings)
            ipc settings open "${PAGE:-appearance}"
            place "kirkshell settings" 210 88 1020 700
            focus "kirkshell settings"
            picture settings ;;
        lock-screen)
            ipc lock lock; sleep 3
            picture lock-screen
            ipc lock unlock; sleep 1 ;;
        overview)
            app gwenview ~/Pictures/Sunrise.png
            place gwenview 380 150 700 470
            app kate ~/Documents/"Trip notes.md"
            place kate 120 200 760 480
            app gnome-calculator
            wait_for 15 there calculator
            there "kirkshell settings" || { ipc settings open appearance; place "kirkshell settings" 210 88 1020 700; }
            sleep 1
            focus gwenview
            ipc shell overview; sleep 2.5
            picture overview
            ipc shell overview; sleep 0.8 ;;
        *) echo "There is no scene $scene." >&2 ;;
    esac
done
