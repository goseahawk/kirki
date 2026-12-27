#!/bin/bash
# Tests for bin/kirkshell-gtk (Kirkshell's look for GTK and GNOME-style apps,
# on while the session runs), in a folder of its own, with a pretend gsettings
# and kwriteconfig6.
#   bash tests/gtk-test.sh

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

export PRETEND=$tmp/pretend PATH=$tmp/bin:$PATH XDG_RUNTIME_DIR=$tmp/run
mkdir -p "$tmp/bin" "$PRETEND" "$XDG_RUNTIME_DIR"

# gsettings: the button layout is in $PRETEND/layout; without it, GNOME's
# settings aren't installed
cat >"$tmp/bin/gsettings" <<'EOF'
#!/bin/bash
echo "gsettings $*" >>"$PRETEND/calls"
[ "$2 $3" = "org.gnome.desktop.wm.preferences button-layout" ] && [ -f "$PRETEND/layout" ] || { echo "No such schema" >&2; exit 1; }
case $1 in
    get) echo "'$(cat "$PRETEND/layout")'" ;;
    set) echo "$4" >"$PRETEND/layout" ;;
esac
EOF
# kwriteconfig6 --file FILE --group Settings --key KEY VALUE
cat >"$tmp/bin/kwriteconfig6" <<'EOF'
#!/bin/bash
echo "kwriteconfig6 $6 $7" >>"$PRETEND/calls"
[ "$1 $3 $4 $5" = "--file --group Settings --key" ] && sed -i "s|^$6=.*|$6=$7|" "$2"
EOF
chmod +x "$tmp/bin/"*

line="@import 'kirkshell.css';"
mine="/* Kirkshell's window buttons are in kirkshell.css */"

# fresh NAME: a config folder of its own, with what KDE's helper writes there
fresh() {
    export XDG_CONFIG_HOME="$tmp/$1"
    gtk3="$XDG_CONFIG_HOME/gtk-3.0"
    gtk4="$XDG_CONFIG_HOME/gtk-4.0"
    mkdir -p "$gtk3" "$gtk4"
    for dir in "$gtk3" "$gtk4"; do
        printf '[Settings]\ngtk-font-name=Google Sans 10\ngtk-theme-name=Breeze\ngtk-decoration-layout=icon:minimize,maximize,close\n' >"$dir/settings.ini"
        echo 'button.titlebutton { background-image: url("assets/close.svg"); }' >"$dir/window_decorations.css"
        echo "/* Kirkshell's */" >"$dir/kirkshell.css"
    done
    printf "@import 'colors.css';\n" >"$gtk3/gtk.css"
    echo "icon:minimize,maximize,close" >"$PRETEND/layout"
    : >"$PRETEND/calls"
}
gtk() { "$here/bin/kirkshell-gtk" "$@" 2>&1; }
text() { cat "$1" 2>&1 | tr '\n' '|'; }
layout() { sed -n 's/^gtk-decoration-layout=//p' "$1/settings.ini"; }
# every file, with what is in it and when it was written
state() { find "$XDG_CONFIG_HOME" -type f -printf '%P %T@ %s\n' | sort; }

# ---------------------------------------------------------------- on

fresh "usual config"
check "on: says nothing" "" "$(gtk on)"
check "GTK 3: Kirkshell's first, then KDE's colors" "$line|@import 'colors.css';|" "$(text "$gtk3/gtk.css")"
check "GTK 4: a gtk.css is made" "$line|" "$(text "$gtk4/gtk.css")"
check "KDE's buttons are out of GTK 3" "$mine|" "$(text "$gtk3/window_decorations.css")"
check "KDE's buttons are out of GTK 4" "$mine|" "$(text "$gtk4/window_decorations.css")"
check "no app icon on the left: GTK 3" ":minimize,maximize,close" "$(layout "$gtk3")"
check "no app icon on the left: GTK 4" ":minimize,maximize,close" "$(layout "$gtk4")"
check "no app icon on the left: GNOME's setting" ":minimize,maximize,close" "$(cat "$PRETEND/layout")"
check "the other settings stay" "gtk-font-name=Google Sans 10" "$(sed -n 2p "$gtk3/settings.ini")"
check "nothing is left behind" "" "$(find "$XDG_CONFIG_HOME" -name '*.kirkshell')"

before=$(state)
: >"$PRETEND/calls"
gtk on >/dev/null
check "a second time changes nothing" "$before" "$(state)"
check "and asks only once" "gsettings get org.gnome.desktop.wm.preferences button-layout" "$(cat "$PRETEND/calls")"

# KDE's helper puts its buttons back when the colors change
echo "KDE's again" >"$gtk3/window_decorations.css"
gtk on >/dev/null
check "KDE's buttons go out again" "$mine|" "$(text "$gtk3/window_decorations.css")"

# ---------------------------------------------------------------- off

gtk off >/dev/null
check "off: GTK 3 has the rest" "@import 'colors.css';|" "$(text "$gtk3/gtk.css")"
check "off: GTK 4 has nothing of Kirkshell's" "" "$(text "$gtk4/gtk.css")"
check "off: nothing is left behind" "" "$(find "$XDG_CONFIG_HOME" -name '*.kirkshell')"
before=$(state)
gtk off >/dev/null
check "off, a second time: nothing changes" "$before" "$(state)"

# ---------------------------------------------------------------- styles of your own

fresh own
printf 'window { color: red; }\n/* no line end */' >"$gtk4/gtk.css"
gtk on >/dev/null
check "your own styles come after Kirkshell's" "$line|window { color: red; }|/* no line end */" "$(text "$gtk4/gtk.css")"
gtk off >/dev/null
check "and stay" "window { color: red; }|/* no line end */" "$(text "$gtk4/gtk.css" | sed 's/|$//')"

# the service and the shell at the same moment
fresh together
wrong=0
for _ in 1 2 3 4 5 6 7 8; do
    echo "window { color: red; }" >"$gtk4/gtk.css"
    gtk on >"$tmp/said" &
    gtk on >>"$tmp/said" &
    wait
    [ "$(text "$gtk4/gtk.css")$(cat "$tmp/said")" = "$line|window { color: red; }|" ] || wrong=$((wrong + 1))
done
check "twice at the same moment: nothing is lost" 0 "$wrong"

fresh link
echo "from somewhere else" >"$tmp/dotfiles.css"
ln -sf "$tmp/dotfiles.css" "$gtk3/gtk.css"
gtk on >/dev/null
check "a gtk.css that is a link stays a link" "$tmp/dotfiles.css" "$(readlink "$gtk3/gtk.css")"
check "and what it points to stays as it is" "from somewhere else|" "$(text "$tmp/dotfiles.css")"
gtk off >/dev/null
check "off: too" "$tmp/dotfiles.css: from somewhere else|" "$(readlink "$gtk3/gtk.css"): $(text "$tmp/dotfiles.css")"

# ---------------------------------------------------------------- another theme

fresh theme
gtk on >/dev/null
sed -i 's/^gtk-theme-name=.*/gtk-theme-name=Adwaita/' "$gtk3/settings.ini"
gtk on >/dev/null
check "another GTK theme: GTK 3 apps are left alone" "@import 'colors.css';|" "$(text "$gtk3/gtk.css")"
check "another GTK theme: GNOME-style apps have the colors" "$line|" "$(text "$gtk4/gtk.css")"
sed -i 's/^gtk-theme-name=.*/gtk-theme-name=Breeze-Dark/' "$gtk3/settings.ini"
gtk on >/dev/null
check "Breeze's dark theme will do" "$line|@import 'colors.css';|" "$(text "$gtk3/gtk.css")"

# ---------------------------------------------------------------- a first session

# before the shell and KDE's helper have written anything
export XDG_CONFIG_HOME="$tmp/first"
mv -f "$PRETEND/layout" "$PRETEND/no-layout"
: >"$PRETEND/calls"
check "a first session: says nothing" "" "$(gtk on)"
gtk on >/dev/null
check "a first session: no error" 0 $?
check "a first session: nothing to do yet" "" "$(find "$XDG_CONFIG_HOME" 2>/dev/null)"
check "without GNOME's settings: nothing is set" "" "$(grep ' set ' "$PRETEND/calls")"
mkdir -p "$XDG_CONFIG_HOME/gtk-4.0" "$XDG_CONFIG_HOME/gtk-3.0"
echo "/* Kirkshell's */" >"$XDG_CONFIG_HOME/gtk-4.0/kirkshell.css"
echo "/* Kirkshell's */" >"$XDG_CONFIG_HOME/gtk-3.0/kirkshell.css"
gtk on >/dev/null
check "no theme yet: GNOME-style apps have the colors" "$line|" "$(text "$XDG_CONFIG_HOME/gtk-4.0/gtk.css")"
check "no theme yet: GTK 3 waits" no "$([ -e "$XDG_CONFIG_HOME/gtk-3.0/gtk.css" ] && echo yes || echo no)"
gtk nonsense >/dev/null
check "anything else: shows how to use it" 2 $?

echo "$checks checks, $failed failed"
[ "$failed" = 0 ]
