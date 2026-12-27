#!/usr/bin/env bash
# Updates an installed kirki for Apple Silicon to this version of the project, without reinstalling.
#
# Run it from the project folder on the installed Mac:
#     sudo ./apply-to-installed.sh
#
# kirk-update runs it for each new kirki version (see UPDATING.md). The version it records is today's
# date, or set KIRK_VERSION=26.11.18 to choose it.
#
# It brings the packages to the newest from Arch Linux ARM and Asahi ALARM, then installs the same files
# and settings as the image: the desktop (Kirkshell), branding, boot splash, GRUB theme, login screen,
# updates and firewall. It never touches the EFI partition (m1n1, U-Boot, the Mac's firmware) or the GRUB
# image there, so the way your Mac boots stays as it is. The Asahi packages keep those up to date
# themselves. Safe to run again.
#
# KIRK_SNAPSHOT_TAKEN=yes skips the snapshot (kirk-update takes one).
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo KIRK_VERSION="${KIRK_VERSION:-}" KIRK_FORCE="${KIRK_FORCE:-}" "$0" "$@"

VERSION=${KIRK_VERSION:-$(date +%y.%m.%d)}
[[ $VERSION =~ ^[0-9]{2}\.[0-9]{2}\.[0-9]{2}(\.[0-9]+)?$ ]] || { echo "Bad version '$VERSION': use YY.MM.DD or YY.MM.DD.N, e.g. 26.11.18 or 26.11.18.1"; exit 1; }
BRAND="kirki $VERSION"
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$HERE/overlay/installed
[[ -d $SRC ]] || { echo "Run this from inside the project folder."; exit 1; }

# ---------------------------------------------------------------------------------------- hardware
eval "$(sh "$SRC"/usr/local/bin/kirk-detect)"
echo "This computer: $(sh "$SRC"/usr/local/bin/kirk-detect --summary)"
if [[ $KIRK_APPLE_SILICON != yes && ${KIRK_FORCE:-} != yes ]]; then
  echo "This is kirki for Apple Silicon Macs, and this computer isn't one, so nothing was changed."
  echo "PCs and Intel Macs use the regular kirkus (github.com/goseahawk/kirkus): set REPO in"
  echo "/etc/kirk-update.conf to goseahawk/kirkus. (KIRK_FORCE=yes overrides this check.)"
  exit 1
fi

# Copy a tree onto /, file by file, owned by root. Programs get 755, everything else 644. Directories
# that already exist keep their permissions. Files listed in KEEP are only installed if missing, so your
# own settings in them survive updates (the last two: which login screen there is). Kirkshell's folder isn't
# copied here: see place_kirkshell.
KEEP=(etc/kirk-update.conf etc/sddm.conf.d/00-kirkus.conf etc/sddm.conf.d/zz-kirkshell-theme.conf)
copy_tree() {
  local from=$1 rel mode k skip
  while IFS= read -r -d '' rel; do
    rel=${rel#./}
    skip=no
    for k in "${KEEP[@]}"; do [[ $rel == "$k" && -e /$rel ]] && skip=yes; done
    [[ $skip == yes ]] && continue
    if [[ -L $from/$rel ]]; then      # (System Update's links to Kirkshell's parts)
      mkdir -p "$(dirname "/$rel")"
      ln -sfnT "$(readlink "$from/$rel")" "/$rel"
      continue
    fi
    case $rel in
      usr/local/bin/*|usr/local/lib/*|usr/lib/systemd/system-sleep/*|etc/grub.d/*) mode=755 ;;
      etc/NetworkManager/dispatcher.d/*) mode=755 ;;
      *) mode=644 ;;
    esac
    install -D -o root -g root -m "$mode" "$from/$rel" "/$rel"
  done < <(cd "$from" && find . -path ./usr/share/kirkshell -prune -o \( -type f -o -type l \) -print0)
}

# Kirkshell's folder is swapped in whole. A desktop that's running watches the files it started with, and
# would start using new ones halfway through a copy; this way it keeps its own until the next login. They're
# removed when the computer starts (usr/lib/tmpfiles.d/kirkshell.conf).
place_kirkshell() {
  local to=/usr/share/kirkshell new=/usr/share/.kirkshell-new
  if diff -rq "$SRC/usr/share/kirkshell" "$to" >/dev/null 2>&1; then return; fi
  rm -rf "$new"
  cp -r "$SRC/usr/share/kirkshell" "$new"
  chown -R root:root "$new"
  chmod -R u=rwX,go=rX "$new"
  if [[ -e $to ]]; then mv -T "$to" "/usr/share/.kirkshell-old-$(date +%s)"; fi
  mv -T "$new" "$to"
}

# --------------------------------------------------------------------------------------- snapshot
# On Btrfs, a snapshot before anything changes, so this can be undone from the boot menu.
if [[ ${KIRK_SNAPSHOT_TAKEN:-no} != yes && $(findmnt -no FSTYPE /) == btrfs && -f /etc/timeshift/timeshift.json ]] \
   && command -v timeshift >/dev/null; then
  if timeshift --create --comments "Before kirki $VERSION" --tags D --scripted >/dev/null 2>&1; then
    echo "Timeshift snapshot taken."
    touch /var/lib/kirk-last-presnapshot    # so the pacman hook doesn't take another
  else
    echo "(snapshot skipped)"
  fi
fi

# ---------------------------------------------------------------------------------------- packages
# Arch Linux ARM and Asahi ALARM only have their newest packages, so an update always brings the whole
# system to those, adding anything kirki needs that's missing. (kirkus picks a day of Arch Linux's instead.)
echo "== packages: the newest from Arch Linux ARM and Asahi ALARM =="
# The desktop: Kirkshell's packages (from kirki's copy of it), and what kirki adds
mapfile -t DESKTOP < <(sed 's/[<>=].*//' "$SRC/usr/share/kirkshell/packages")
DESKTOP+=(sddm kio-fuse qqc2-desktop-style noto-fonts-emoji xorg-xhost)
PKGS=("${DESKTOP[@]}" discover flatpak xf86-input-libinput plymouth power-profiles-daemon zram-generator
      python calamares cage xorg-server-xwayland)
# wanted, but not fatal if Arch Linux ARM doesn't have them (the same as in image/setup.sh)
OPTIONAL=(fastfetch ufw plasma-firewall plasma-systemmonitor kimageformats)
MISSING=()
for p in "${PKGS[@]}"; do pacman -Qq "$p" >/dev/null 2>&1 || MISSING+=("$p"); done

set_release_key() {   # KEY VALUE in /etc/kirk-release, read by kirk-branding and kirk-update
  touch /etc/kirk-release
  if grep -q "^$1=" /etc/kirk-release; then sed -i "s|^$1=.*|$1=$2|" /etc/kirk-release
  else echo "$1=$2" >> /etc/kirk-release; fi
}

# pacman, tried up to three times: a mirror can stall during a big download (pacman keeps what it got).
pacman_tries() {
  local try
  for try in 1 2 3; do
    pacman "$@" && return 0
    (( try < 3 )) || break
    echo "Trying again in a minute..."
    sleep 60
  done
  return 1
}

# Packages Arch Linux ARM has dropped, that were only installed for other Arch packages: removed before upgrading
# when everything that needs them is being upgraded too (or nothing does), since Arch's newer versions
# don't need them. Kept, they'd block newer versions of the libraries they were built against ("installing
# icu breaks dependency required by freerdp2"). Anything you installed yourself, or built (the AUR), and
# anything still needed by something not being upgraded, is left alone.
drop_gone_deps() {
  local -a gone=()
  local -A newer=() cand=() req=()
  local name who r changed
  mapfile -t gone < <(pacman -Qdmq 2>/dev/null)
  (( ${#gone[@]} )) || return 0
  while read -r name; do newer[$name]=1; done < <(pacman -Qqu 2>/dev/null)
  while IFS=$'\t' read -r name who r; do
    if [[ $who == *@archlinuxarm.org* ]]; then cand[$name]=1; req[$name]=$r; fi
  done < <(LC_ALL=C pacman -Qi "${gone[@]}" | awk '
    /^Name / { name = $3 }
    /^Packager / { sub(/^Packager *: */, ""); who[name] = $0 }
    /^[A-Za-z]/ { inreq = ($1 == "Required" && $2 == "By"); if (inreq) { sub(/^Required By *: */, ""); req[name] = $0 }; next }
    inreq { req[name] = req[name] " " $0 }
    END { for (n in who) print n "\t" who[n] "\t" req[n] }')
  changed=yes
  while [[ $changed == yes ]]; do
    changed=no
    for name in "${!cand[@]}"; do
      for r in ${req[$name]:-}; do
        [[ $r == None || -n ${newer[$r]:-} || -n ${cand[$r]:-} ]] && continue
        unset "cand[$name]"; changed=yes; break
      done
    done
  done
  (( ${#cand[@]} )) || return 0
  echo "Removing packages Arch Linux ARM no longer has, which nothing will need: ${!cand[*]}"
  pacman -Rdd --noconfirm "${!cand[@]}"
}

# 2026-12-24: gcc-libs is only a list of the libraries it was split into, and goes with Arch's next gcc.
# Nothing from Arch needs it any more, so drop_gone_deps removes it then. But something you built (the AUR)
# may still need it, and if the new gcc replaces it, pacman refuses the whole update. So once Arch no longer
# has it, pacman leaves it as it is. (kirk-update does the same.)
LEAVE=()
leave_gcc_libs() {
  LEAVE=()
  if pacman -Qq gcc-libs >/dev/null 2>&1 && ! pacman -Si gcc-libs >/dev/null 2>&1; then
    LEAVE=(--ignore gcc-libs)
  fi
}

# Every step but the last leaves the system as it was: the packages are all downloaded before any is
# installed. Kirkshell also needs a new enough Hyprland and Quickshell, so check that Arch Linux ARM has them.
update_packages() {
  local k v want
  local -a keys=()
  # one snapshot before the whole update: keep the pacman hook from taking more along the way
  if [[ -n $(find /var/lib/kirk-last-presnapshot -mmin -120 2>/dev/null) ]]; then
    touch /var/lib/kirk-last-presnapshot
  fi
  pacman_tries -Sy --noconfirm || return 1
  while read -r want; do
    [[ $want == *'>='* ]] || continue
    k=${want%%>=*} want=${want#*>=}
    v=$(LC_ALL=C pacman -Si "$k" 2>/dev/null | awk '/^Version/ {print $3; exit}' || true)
    if [[ -z $v ]] || (( $(vercmp "$v" "$want") < 0 )); then
      echo "This version of kirki needs $k $want, and Arch Linux ARM has ${v:-none} so far. Try again in a few days."
      return 1
    fi
  done < "$SRC/usr/share/kirkshell/packages"
  # the signing keys first, so packages signed with newer ones install
  for k in archlinuxarm-keyring asahi-alarm-keyring; do
    if pacman -Qqu "$k" >/dev/null 2>&1; then keys+=("$k"); fi
  done
  if (( ${#keys[@]} )); then pacman_tries -S --noconfirm "${keys[@]}" || return 1; fi
  leave_gcc_libs
  drop_gone_deps || return 1
  pacman_tries -Suw --noconfirm "${LEAVE[@]}" "${MISSING[@]}" || return 1
  pacman_tries -Su --noconfirm "${LEAVE[@]}" "${MISSING[@]}"
}
if ! update_packages; then
  echo "Updating the packages failed; kirki's own files weren't changed."
  exit 1
fi
for p in "${OPTIONAL[@]}"; do
  pacman -Qq "$p" >/dev/null 2>&1 || pacman -S --noconfirm "$p" || echo "($p isn't available; skipped)"
done

# ------------------------------------------------------------------------------------------- files
echo "== kirki files =="
# Theme folders belong to kirki entirely, and Kirkshell's parts come only with kirki: replace them, so
# files a newer version dropped go too. (Not the ready-made parts in /usr/lib/kirkus, which came with the image:
# Kirkshell only uses them if they fit, and makes its own if not.)
rm -rf /usr/share/plymouth/themes/kirkus /boot/grub/themes/kirkus /usr/share/sddm/themes/kirkus \
       /usr/share/icons/kirkus /usr/share/icons/kirkus-light /usr/share/wallpapers/kirkus \
       /usr/share/kirkus /usr/share/calamares-kirkus /usr/lib/systemd/user/kirkshell-*
if [[ -d $SRC/usr/share/sddm/themes/kirkshell && -d /usr/share/sddm/themes/kirkshell ]]; then
  # (all but your own changes to it)
  find /usr/share/sddm/themes/kirkshell -mindepth 1 ! -name theme.conf.user -delete || true
fi
copy_tree "$SRC"
place_kirkshell
systemctl daemon-reload
# kirki's folders that the desktop watches (usr/lib/tmpfiles.d/kirkus.conf), there from now on and not only
# after a restart: what appears in a folder that wasn't there as the desktop started goes unseen
systemd-tmpfiles --create kirkus.conf >/dev/null 2>&1 || true

# version and hardware, read by kirk-branding and kirk-update
set_release_key VERSION "$VERSION"
set_release_key HW_APPLE_SILICON "$KIRK_APPLE_SILICON"
/usr/local/bin/kirk-branding

# ---------------------------------------------------------------------------------------- services
systemctl enable power-profiles-daemon.service || true
systemctl enable speakersafetyd.service 2>/dev/null || true
# firewall: turned on once (see kirk-firewall-setup); after that it's left as you set it
command -v ufw >/dev/null && { systemctl enable --now kirk-firewall-setup.service || true; }
# grub-btrfsd picks up its Timeshift settings on restart
systemctl try-restart grub-btrfsd.service 2>/dev/null || true
# automatic updates, unless you've turned them off ("notify" needs the timer too: it looks for new versions)
if grep -q '^AUTO_SYSTEM_UPDATE=no\>' /etc/kirk-update.conf 2>/dev/null; then
  systemctl disable --now kirk-auto-update.timer 2>/dev/null || true
else
  systemctl enable --now kirk-auto-update.timer || true
fi
# First-start setup: only ever on a fresh install. This system is already set up.
mkdir -p /var/lib/kirkus
[[ -e /var/lib/kirkus/setup-done ]] || touch /var/lib/kirkus/setup-done
systemctl disable kirk-setup.service 2>/dev/null || true

# ----------------------------------------------------------------------------------- desktop & apps
echo "== desktop =="
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo \
  || echo "Could not add Flathub (offline?). Run this again later to add it."
/usr/local/bin/kirk-install-fonts || true
/usr/local/bin/kirk-keyboard-default || true
for d in hicolor kirkus kirkus-light; do gtk-update-icon-cache -q -t -f /usr/share/icons/$d 2>/dev/null || true; done

# ------------------------------------------------------------------------------------- boot splash
echo "== boot splash =="
# Rebuilding the boot image on a system that boots fine today (the snapshot at the top covers it):
# keep a copy of mkinitcpio.conf, and put it back automatically if the rebuild fails.
SPLASH_OK=no
cp /etc/mkinitcpio.conf /etc/mkinitcpio.conf.kirkus-backup
# plymouth right after udev; Asahi's own hook (asahi) stays first, before udev
sed -i -E '/^HOOKS=/{/[( ]plymouth[ )]/!s/([( ])(udev|systemd)([ )])/\1\2 plymouth\3/}' /etc/mkinitcpio.conf
if ! grep -qE '^HOOKS=.*[( ]plymouth[ )]' /etc/mkinitcpio.conf; then
  echo "WARNING: couldn't find udev or systemd in HOOKS, so the boot splash was not enabled."
  cp /etc/mkinitcpio.conf.kirkus-backup /etc/mkinitcpio.conf
elif ! grep -qE '^HOOKS=.*[( ]asahi[ )]' /etc/mkinitcpio.conf; then
  echo "WARNING: the asahi hook is missing from HOOKS in /etc/mkinitcpio.conf. Not rebuilding the"
  echo "         boot image; add 'asahi' right after 'base' first, or the Mac's firmware won't load."
  cp /etc/mkinitcpio.conf.kirkus-backup /etc/mkinitcpio.conf
else
  plymouth-set-default-theme kirkus
  if mkinitcpio -P; then
    SPLASH_OK=yes
  else
    echo "WARNING: rebuilding the boot image failed. Restoring the previous setup..."
    cp /etc/mkinitcpio.conf.kirkus-backup /etc/mkinitcpio.conf
    mkinitcpio -P && echo "Restored. Your system boots exactly as before." \
      || echo "!! Restore also failed. Do NOT restart; paste this output to get help."
  fi
fi

# -------------------------------------------------------------------------------------------- GRUB
echo "== GRUB menu =="
# Set KEY=VALUE in a defaults file: replace the first (possibly commented-out) line, else append.
set_var() {
  local key=$1 val=$2 f=$3
  if grep -qE "^#?[[:space:]]*$key=" "$f"; then
    sed -i -E "0,/^#?[[:space:]]*$key=/s|^#?[[:space:]]*$key=.*|$key=$val|" "$f"
  else
    echo "$key=$val" >> "$f"
  fi
}
G=/etc/default/grub
set_var GRUB_DISTRIBUTOR "\"$BRAND\"" $G
set_var GRUB_TIMEOUT 2 $G
set_var GRUB_TIMEOUT_STYLE hidden $G
set_var GRUB_THEME '"/boot/grub/themes/kirkus/theme.txt"' $G
set_var GRUB_TERMINAL_OUTPUT gfxterm $G
set_var GRUB_GFXMODE auto $G
set_var GRUB_GFXPAYLOAD_LINUX keep $G      # no flicker between GRUB and the boot splash
set_var GRUB_DISABLE_BOOTNEXT true $G      # no "(EFI BootNext)" entries for the firmware's boot options
if [[ $SPLASH_OK == yes ]]; then
  sed -i -E '/^GRUB_CMDLINE_LINUX_DEFAULT=/{/splash/!s/"$/ splash"/}' $G
fi
if [[ -f /etc/default/grub-btrfs/config ]]; then
  set_var GRUB_BTRFS_SUBMENUNAME "\"$BRAND snapshots\"" /etc/default/grub-btrfs/config
  set_var GRUB_BTRFS_TITLE_FORMAT '("date" "description")' /etc/default/grub-btrfs/config
fi
/usr/local/bin/kirk-grub-theme-font || true
# grub-mkconfig only replaces grub.cfg if the new one passes its syntax check, so a failure here
# leaves your current, working boot menu in place.
grub-mkconfig -o /boot/grub/grub.cfg \
  || echo "WARNING: grub-mkconfig failed; your existing boot menu was left as it was and still works."

echo
echo "kirki $VERSION is installed. Restart to see everything."
