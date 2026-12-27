#!/bin/bash
# Puts kirki's own Kirkshell (kirkshell/source: kirkus's, with kirki's name and texts) where every account
# finds it, in overlay/installed.
#
#     kirkshell/update.sh
#
# Run it after changing anything in kirkshell/source. Kirkshell's own installer sets it up for one account, in
# the home folder. kirki has it for every account, so this puts the same files where all of them find it:
# Kirkshell itself in /usr/share/kirkshell, and what the installer links into an account or adds to the system
# in the folders below. Only the path in them is changed. It also notes which packages Kirkshell uses, for the
# image and the updates, and which version it is.
#
# New versions of Kirkshell come by way of kirkus, which merges them into its own copy: DEVELOPMENT.md,
# "Bringing over changes from kirkus". Look at the result (git status, git diff), then commit it.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$HERE/source
UPSTREAM=$HERE/upstream      # the version of Kirkshell it has merged in last (kirkus's kirkshell/merge.sh writes it)
TREE=$(cd "$HERE/../overlay/installed" && pwd)
SHARE=$TREE/usr/share/kirkshell
LOGIN=$TREE/usr/share/sddm/themes/kirkshell
LOGIN_ON=$TREE/etc/sddm.conf.d/zz-kirkshell-theme.conf
fail() { echo "kirkshell/update.sh: $*" >&2; exit 1; }

# What Kirkshell's installer takes from its share folder, and what it puts outside the home folder. Something
# new there may be a new step of the installer, which kirki has to do its own way: look at install.sh, add
# the step below if it needs one, then add the name here. (What Kirkshell only reads from its own folder comes
# along by itself.)
KNOWN_SHARE="hyprland-portals.conf hyprland-user.lua kirkshell-admin kirkshell-applications.menu
kirkshell-colors.qml kirkshell-keyboard-wake kirkshell-session kirkshell-settings.desktop
kirkshell.desktop org.kirkshell.admin.policy"
KNOWN_SYSTEM="/usr/lib/systemd/system-sleep/kirkshell-keyboard-wake /usr/local/bin/kirkshell-session
/usr/local/lib/kirkshell/kirkshell-admin /usr/share/polkit-1/actions/org.kirkshell.admin.policy
/usr/share/wayland-sessions/kirkshell.desktop"
# The same for the functions its installer sets an account up with ("configure" in install.sh). kirk-session
# does what an account in kirki needs of them: a new one that belongs before the desktop starts can go in its
# line with installer_step. New ones in "theme", the account's look, come along by themselves:
# kirk-session-theme runs it as it is.
KNOWN_STEPS="check_config die finished forget_maximized in_kirkshell info login_screen step system_file theme
titlebars tray"
# And for the fonts it downloads (get_font, get_clock_font): kirki has them for every account, in
# /usr/share/fonts/kirkus.
KNOWN_FONTS="DMSans[opsz,wght].ttf GoogleSans[GRAD,opsz,wght].ttf GoogleSans-Italic[GRAD,opsz,wght].ttf"

(( $# == 0 )) || fail "this takes no arguments any more: kirki has Kirkshell's source in kirkshell/source."
upstream() { sed -n "s/^$1=//p" "$UPSTREAM"; }
COMMIT=$(upstream commit)
[[ $COMMIT =~ ^[0-9a-f]{40}$ && $(upstream date) =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ && $(upstream time) =~ ^[0-9]+$ ]] \
  || fail "$UPSTREAM doesn't say which version of Kirkshell kirkshell/source has merged in"

# ----------------------------------------------------------------------------- is it as this expects?
for f in bin/kirkshell bin/kirkshell-start bin/kirkshell-titlebars bin/kirkshell-xembed-tray hypr/hyprland.lua \
         quickshell/shell.qml plugins/minimize/main.cpp tray/xembed-tray.c install.sh; do
  [[ -f $SRC/$f ]] || fail "Kirkshell has no $f any more. This script and kirk-session need a look."
done
sorted() { tr -s ' \n' '\n' <<<"$*" | sed '/^$/d' | sort; }
used=$(grep -oE '\$\{?DEST\}?"?/share/[^ "'"'"';)]*' "$SRC/install.sh" | sed 's|.*/share/||' | sort -u)
[[ $used == *hyprland-user.lua* ]] || fail "couldn't read what Kirkshell's installer takes from its share folder"
new=$(comm -13 <(sorted "$KNOWN_SHARE") <(echo "$used"))
[[ -z $new ]] || fail "Kirkshell's installer uses something new from its share folder: $(echo $new). See KNOWN_SHARE in this script."
new=$(comm -13 <(sorted "$KNOWN_SYSTEM") \
  <(sed -n 's/^ *system_file "[^"]*" \([^ ]*\) .*/\1/p' "$SRC/install.sh" | sort -u))
[[ -z $new ]] || fail "Kirkshell's installer adds something new to the system: $(echo $new). See KNOWN_SYSTEM in this script."
new=$(grep -rl 'local/share/kirkshell' "$SRC"/{bin,hypr,quickshell,share} \
  | grep -v -e '/share/kirkshell-session$' -e '/hypr/kirkshell/session.lua$' || true)
[[ -z $new ]] || fail "these expect Kirkshell in the home folder: $(echo $new)"
functions=$(sed -n 's/^\([a-z0-9_]*\)() {.*/\1/p' "$SRC/install.sh" | sort -u)
new=$(comm -13 <(sorted "$KNOWN_STEPS") <(sed -n '/^configure() {/,/^}/p' "$SRC/install.sh" | sed '1d; s/#.*//' \
  | tr -cs 'a-z0-9_' '\n' | sort -u | comm -12 - <(echo "$functions")))
[[ -z $new ]] || fail "Kirkshell's installer has a new step for accounts: $(echo $new). See KNOWN_STEPS in this script."
new=$(comm -13 <(sorted "$KNOWN_FONTS") <(sed -n '/^get_font() {/,/^}/p; /^get_clock_font() {/,/^}/p' "$SRC/install.sh" \
  | grep -o "'[^' ]*\.[to]tf'" | tr -d "'" | sort -u))
[[ -z $new ]] || fail "Kirkshell uses a font kirki doesn't have: $new. See KNOWN_FONTS in this script."
# kirk-session-theme runs the installer's steps, with some of its functions replaced
for f in main theme $(sed -n 's/^\([a-z0-9_]*\)() {.*/\1/p' "$TREE/usr/local/bin/kirk-session-theme"); do
  grep -qx "$f" <<<"$functions" || fail "Kirkshell's installer has no function $f any more. kirk-session-theme needs a look."
done
[[ $(tail -n 1 "$SRC/install.sh") == 'main "$@"; exit $?' ]] \
  || fail "the last line of Kirkshell's install.sh isn't the one that starts it any more. See installer-steps.sh in this script."

# list NAME: the packages in an array of Kirkshell's installer, one per line ("hyprland>=0.57")
list() {
  awk -v name="$1" 'index($0, name "=(") == 1 { on = 1; $0 = substr($0, length(name) + 3) }
    on { sub(/#.*/, ""); end = sub(/\).*/, ""); print; if (end) exit }' "$SRC/install.sh" \
    | tr -d "'\"" | tr -s ' \t' '\n' | sed '/^$/d'
}
packages=$(list PACKAGES) keep=$(list KEEP)
(( $(wc -l <<<"$packages") > 20 && $(wc -l <<<"$keep") > 5 )) || fail "couldn't read the package lists in Kirkshell's install.sh"
! grep -Evx '[a-z0-9@._+-]+(>=[0-9.]+)?' <<<"$packages
$keep" || fail "couldn't make sense of these packages in Kirkshell's install.sh"
accent=$(sed -n 's/^ACCENT=\([0-9]*,[0-9]*,[0-9]*\)$/\1/p' "$SRC/install.sh")
[[ -n $accent ]] || fail "couldn't find the accent color to start with (ACCENT) in Kirkshell's install.sh"

# ---------------------------------------------------------------------------------------- its files
rm -rf "$SHARE" "$TREE/usr/local/lib/kirkshell"
rm -f "$TREE"/usr/lib/systemd/user/kirkshell-* "$TREE/usr/lib/systemd/system-sleep/kirkshell-keyboard-wake" \
      "$TREE/usr/share/applications/kirkshell-settings.desktop" "$TREE/etc/xdg/menus/kirkshell-applications.menu" \
      "$TREE/etc/xdg/xdg-desktop-portal/hyprland-portals.conf" \
      "$TREE/usr/share/polkit-1/actions/org.kirkshell.admin.policy"
mkdir -p "$SHARE" "$TREE/usr/lib/systemd/user"
cp -r "$SRC"/{bin,hypr,plugins,quickshell,share,tray} "$SHARE/"
rm -f "$SHARE"/share/{kirkshell-session,kirkshell.desktop}      # kirki has its own (kirk-session)
install -m755 "$HERE/install.sh" "$SHARE/install.sh"            # what "kirkshell update" runs here
{
  echo "# Kirkshell's own installer, without its last line, which starts it: kirk-session and kirk-session-theme use its steps."
  sed '1d; $d' "$SRC/install.sh"
} > "$SHARE/installer-steps.sh"

here='s|%h/\.local/share/kirkshell|/usr/share/kirkshell|g'
for unit in "$SRC"/systemd/*; do
  sed "$here" "$unit" > "$TREE/usr/lib/systemd/user/${unit##*/}"
done
! grep -l '%h' "$TREE"/usr/lib/systemd/user/kirkshell-* || fail "these units use the home folder in a way this doesn't know"

put() { install -Dm"$3" "$SRC/share/$1" "$TREE/$2"; }
put kirkshell-applications.menu etc/xdg/menus/kirkshell-applications.menu 644
put hyprland-portals.conf       etc/xdg/xdg-desktop-portal/hyprland-portals.conf 644
put kirkshell-keyboard-wake     usr/lib/systemd/system-sleep/kirkshell-keyboard-wake 755
put kirkshell-admin             usr/local/lib/kirkshell/kirkshell-admin 755
put org.kirkshell.admin.policy  usr/share/polkit-1/actions/org.kirkshell.admin.policy 644
put kirkshell-settings.desktop  usr/share/applications/kirkshell-settings.desktop 644
sed -i 's|@KIRKSHELL@|/usr/share/kirkshell|g' "$TREE/usr/share/applications/kirkshell-settings.desktop"

# Its login screen, which looks like the lock screen. Kirkshell's installer puts it together on each computer
# and turns it on once (login_screen); kirki brings it ready made, turned on, with its own bird. Its fonts are
# in /usr/share/fonts already. The second file is the switch: updates leave the one a computer has alone.
rm -rf "$LOGIN" "$LOGIN_ON"
if [[ -e $SRC/bin/kirkshell-login-theme ]]; then
  grep -qF "/${LOGIN_ON##*/}" "$SRC/share/kirkshell-admin" \
    || fail "Kirkshell turns its login screen on some other way now. See LOGIN_ON in this script, and kirk-login-theme."
  XDG_DATA_HOME=$TREE/usr/share "$SRC/bin/kirkshell-login-theme" "$LOGIN" || fail "couldn't make the login screen"
  grep -q '^bird=' "$LOGIN/theme.conf" || fail "the login screen has no bird. See kirkshell-login-theme."
  rm -rf "$LOGIN/fonts"
  printf '%s\n' "# Kirkshell Settings > Appearance > Login screen, or kirk-login-theme, turns this on and off." \
    "[Theme]" "Current=kirkshell" > "$LOGIN_ON"
fi

echo "$packages" > "$SHARE/packages"         # needed: installed if they're missing
echo "$keep" > "$SHARE/packages-kept"        # used if they're there: never removed along with others
# What kirk-session-theme tells kirki's Kirkshell by: it changes whenever anything in it does
kirkus=$(cd "$SHARE" && find . -type f ! -path ./version -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum | cut -c1-12)
{
  echo "commit=$COMMIT"                       # Kirkshell's own version that it has every change of
  echo "date=$(upstream date)"                # (and that one's day and time)
  echo "time=$(upstream time)"
  echo "accent=$accent"
  echo "kirkus=$kirkus"                       # kirki's version of it
} > "$SHARE/version"
echo "kirki's Kirkshell ($kirkus, with Kirkshell's changes up to ${COMMIT:0:7} of $(upstream date)) is in overlay/installed now."
