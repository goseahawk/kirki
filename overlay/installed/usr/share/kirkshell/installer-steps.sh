# Kirkshell's own installer, without its last line, which starts it: kirk-session and kirk-session-theme use its steps.
# Kirkshell: a desktop built on Hyprland and Quickshell, in the Kirkus style,
# using the KDE apps you already have.
#
#   Install:  curl -fsSL https://raw.githubusercontent.com/goseahawk/Kirkshell/HEAD/install.sh | bash
#   Update:   kirkshell update      (or run the install line again)
#   Remove:   kirkshell uninstall
#
# Everything below runs from main(), called on the very last line, so a
# download that stops halfway never runs half a script.

REPO_URL=${KIRKSHELL_REPO:-https://github.com/goseahawk/Kirkshell.git}
KIRKUS_URL=${KIRKSHELL_KIRKUS_REPO:-https://github.com/goseahawk/kirkus.git}

# Packages Kirkshell uses (Plasma isn't one of them). qt6ct sets the look of
# Qt apps when Plasma isn't installed; nano is for fixing things on a text
# console.
PACKAGES=(
    'hyprland>=0.57' 'quickshell>=0.3' hypridle xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
    wl-clipboard cliphist grim slurp brightnessctl libnotify qt6-wayland qt6-imageformats qt6ct
    xdg-user-dirs xdg-utils git polkit kwallet-pam kded kconfig kde-cli-tools kde-gtk-config bluedevil
    dolphin konsole breeze breeze-icons breeze-gtk noto-fonts ttf-hack upower kdialog nano accountsservice
    gcc make pkgconf    # to build title bars, minimizing and older apps' tray icons here
)
# Kept when they're already there: what Kirkshell's menus and login use (Wi-Fi,
# Bluetooth, sound, power modes, the login screen, printing), System Monitor
# (Ctrl+Esc), emoji, and what KDE apps use from Plasma's packages (more
# picture formats, remote files in other apps, the look of some apps)
KEEP=(networkmanager bluez bluez-utils pipewire pipewire-pulse wireplumber power-profiles-daemon sddm
    cups ipp-usb plasma-systemmonitor noto-fonts-emoji kimageformats kio-fuse qqc2-desktop-style)

usage() {
    cat <<'EOF'
Kirkshell installer

  curl -fsSL https://raw.githubusercontent.com/goseahawk/Kirkshell/HEAD/install.sh | bash
  curl -fsSL https://raw.githubusercontent.com/goseahawk/Kirkshell/HEAD/install.sh | bash -s -- OPTIONS

Options:
  --update        get the newest version (the same as installing again)
  --uninstall     remove Kirkshell (your settings and the packages stay)
  --branch NAME   install another branch of Kirkshell
  --no-theme      leave your colors, icons, font and Konsole profile as they are
  --theme         use the Kirkus theme again after --no-theme
  --yes           do not ask before installing packages or removing
EOF
}

# ---------------------------------------------------------------- output

if [ -t 1 ]; then
    c_bold=$'\e[1m' c_warn=$'\e[33m' c_err=$'\e[31m' c_off=$'\e[0m'
else
    c_bold="" c_warn="" c_err="" c_off=""
fi
step() { printf '%s==> %s%s\n' "$c_bold" "$*" "$c_off"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '%s    %s%s\n' "$c_warn" "$*" "$c_off" >&2; }
die() { printf '%sError: %s%s\n' "$c_err" "$*" "$c_off" >&2; exit 1; }

# Is there a keyboard to ask? (stdin is the script itself under curl | bash)
have_tty() { { : </dev/tty; } 2>/dev/null; }

# ask QUESTION: yes or no, from the keyboard; no if nobody can answer
ask() {
    [ "$YES" = 1 ] && return 0
    have_tty || return 1
    local reply
    printf '%s [y/N] ' "$1" >/dev/tty
    read -r reply </dev/tty || return 1
    case $reply in [yY]*) return 0 ;; *) return 1 ;; esac
}

# say why the password is needed, unless sudo will not ask for it
sudo_note() {
    sudo -n true 2>/dev/null || info "Your password is needed to $1."
}

update_hint() {
    if [ -e /etc/kirk-release ]; then
        echo "Update kirki first (System Update, or: sudo kirk-update)"
    else
        echo "Update your system first (sudo pacman -Syu)"
    fi
}

in_kirkshell() { [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && [ -n "${KIRKSHELL_DIR:-}" ]; }

# Is a Kirkshell session of this account running, here or on another screen?
kirkshell_running() {
    local pid
    for pid in $(pgrep -u "$(id -u)" -x Hyprland 2>/dev/null); do
        grep -qz '^KIRKSHELL_DIR=' "/proc/$pid/environ" 2>/dev/null && return 0
    done
    return 1
}

# ---------------------------------------------------------------- install

preflight() {
    [ "$(id -u)" != 0 ] || die "Run this as yourself, not as root (no sudo in front). It asks for your password when it needs it."
    [ -n "${HOME:-}" ] && [ -d "$HOME" ] || die "HOME is not set."
    command -v pacman >/dev/null || die "Kirkshell is made for Arch Linux, and pacman was not found."
    command -v sudo >/dev/null || die "sudo is needed. Install it and allow your account to use it, then try again."
}

packages() {
    local missing=() dep opts=(--needed)
    while IFS= read -r dep; do
        [ -n "$dep" ] && missing+=("${dep%%[<>=]*}")
    done < <(pacman -T "${PACKAGES[@]}")
    if [ ${#missing[@]} -gt 0 ]; then
        step "Installing packages: ${missing[*]}"
        sudo_note "install them"
        if [ "$YES" = 1 ] || ! have_tty; then
            opts+=(--noconfirm)
            sudo pacman -S "${opts[@]}" "${missing[@]}" </dev/null
        else
            # pacman asks before installing; answer from the keyboard
            # shellcheck disable=SC2024
            sudo pacman -S "${opts[@]}" "${missing[@]}" </dev/tty
        fi || die "The packages were not installed. If pacman showed an error: $(update_hint), then run this again."
    fi
    [ -z "$(pacman -T 'hyprland>=0.57' 'quickshell>=0.3')" ] ||
        die "Kirkshell needs Hyprland 0.57 and Quickshell 0.3 or newer. $(update_hint), then run this again."
    keep_packages
}

# Mark the packages Kirkshell uses as installed on purpose, so that removing
# other packages (Plasma, for one) doesn't take them along
keep_packages() {
    local names=() deps=() p
    for p in "${PACKAGES[@]}" "${KEEP[@]}"; do names+=("${p%%[<>=]*}"); done
    while IFS= read -r p; do
        [ -n "$p" ] && deps+=("$p")
    done < <(pacman -Qdq "${names[@]}" 2>/dev/null)
    [ ${#deps[@]} -gt 0 ] || return 0
    sudo_note "keep the packages Kirkshell uses (${deps[*]})"
    sudo pacman -D --asexplicit "${deps[@]}" >/dev/null ||
        warn "Could not mark ${deps[*]} as installed on purpose."
}

fetch() {
    local branch aside clone=(--depth 1)
    if [ -e "$DEST" ] && [ ! -d "$DEST/.git" ]; then
        aside="$DEST.old-$(date +%Y%m%d-%H%M%S)"
        mv "$DEST" "$aside" || die "Could not move $DEST out of the way."
        warn "Moved the old $DEST to $aside"
    fi
    if [ -d "$DEST/.git" ]; then
        step "Getting the newest Kirkshell"
        branch=$BRANCH
        [ -n "$branch" ] || branch=$(git -C "$DEST" symbolic-ref --short -q HEAD) || branch=""
        if [ -n "$(git -C "$DEST" status --porcelain 2>/dev/null)" ]; then
            git -C "$DEST" stash push -q -u -m "Put aside by the Kirkshell update on $(date '+%F %R')" &&
                warn "Changes made inside $DEST were put aside (git -C $DEST stash list). Your own settings belong in $CONFIG_HOME/kirkshell."
        fi
        if ! git -C "$DEST" fetch -q --depth 1 origin "${branch:-HEAD}" 2>/dev/null; then
            [ -z "$BRANCH" ] || die "Could not download the \"$BRANCH\" version of Kirkshell. Check its name and the internet connection."
            # the version this followed may be gone (merged): follow the main one
            branch=$(git -C "$DEST" ls-remote --symref origin HEAD 2>/dev/null |
                awk '$1 == "ref:" { sub("^refs/heads/", "", $2); print $2; exit }')
            if [ -z "$branch" ] || ! git -C "$DEST" fetch -q --depth 1 origin "$branch"; then
                die "Could not download Kirkshell. Check the internet connection and try again."
            fi
        fi
        if [ -n "$branch" ]; then
            git -C "$DEST" checkout -q -B "$branch" FETCH_HEAD
        else
            git -C "$DEST" reset -q --hard FETCH_HEAD
        fi || die "Could not update $DEST."
    else
        step "Downloading Kirkshell"
        [ -n "$BRANCH" ] && clone+=(--branch "$BRANCH")
        mkdir -p "${DEST%/*}"
        if ! git clone -q "${clone[@]}" "$REPO_URL" "$DEST"; then
            [ -z "$BRANCH" ] || die "Could not download the \"$BRANCH\" version of Kirkshell. Check its name and the internet connection."
            die "Could not download Kirkshell. Check the internet connection and try again."
        fi
    fi
}

# ---------------------------------------------------------------- set up

# system_file SOURCE TARGET MODE WHY: put a file outside your home folder
system_file() {
    if [ -f "$2" ] && [ "$(sha256sum <"$1")" = "$(sha256sum <"$2")" ] && [ "$(stat -c %a "$2")" = "$3" ]; then
        return 0
    fi
    sudo_note "$4"
    sudo install -Dm"$3" "$1" "$2" || die "Could not write $2."
}

configure() {
    local units=$CONFIG_HOME/systemd/user portal=$CONFIG_HOME/xdg-desktop-portal/hyprland-portals.conf link unit
    [ -f "$DEST/quickshell/shell.qml" ] || die "Kirkshell's files are missing from $DEST. Run the installer again."
    step "Setting up Kirkshell"

    # The "kirkshell" command
    mkdir -p "$HOME/.local/bin"
    ln -sfn "$DEST/bin/kirkshell" "$HOME/.local/bin/kirkshell"

    # "Kirkshell Settings" in the app launcher (shown in Kirkshell only)
    mkdir -p "$DATA_HOME/applications"
    sed "s|@KIRKSHELL@|$DEST|g" "$DEST/share/kirkshell-settings.desktop" > "$DATA_HOME/applications/kirkshell-settings.desktop"
    rm -f "$DATA_HOME/applications/kirkshell-displays.desktop"   # its old name

    # What runs in the session: the panel, clipboard history, screen locking
    mkdir -p "$units"
    for link in "$units"/kirkshell-*; do
        if [ -L "$link" ] && [ ! -e "$link" ]; then rm -f "$link"; fi
    done
    for unit in "$DEST"/systemd/*; do
        ln -sfn "$unit" "$units/${unit##*/}"
    done
    systemctl --user daemon-reload 2>/dev/null

    # Your own settings, kept through updates
    mkdir -p "$CONFIG_HOME/kirkshell"
    [ -e "$CONFIG_HOME/kirkshell/hyprland.lua" ] || cp "$DEST/share/hyprland-user.lua" "$CONFIG_HOME/kirkshell/hyprland.lua"

    # The app menu KDE apps show ("Open with")
    mkdir -p "$CONFIG_HOME/menus"
    ln -sfn "$DEST/share/kirkshell-applications.menu" "$CONFIG_HOME/menus/kirkshell-applications.menu"

    # KDE's file picker and "Open with" window for all apps
    if [ ! -e "$portal" ] || grep -q '^# Written by Kirkshell' "$portal"; then
        mkdir -p "${portal%/*}"
        cp "$DEST/share/hyprland-portals.conf" "$portal"
    else
        info "Kept your own $portal"
    fi

    # "Kirkshell" on the login screen
    system_file "$DEST/share/kirkshell-session" /usr/local/bin/kirkshell-session 755 "add Kirkshell to the login screen"
    system_file "$DEST/share/kirkshell.desktop" /usr/share/wayland-sessions/kirkshell.desktop 644 "add Kirkshell to the login screen"
    # A USB keyboard wakes the computer from sleep (on a Mac too)
    system_file "$DEST/share/kirkshell-keyboard-wake" /usr/lib/systemd/system-sleep/kirkshell-keyboard-wake 755 "let a USB keyboard wake the computer"
    # What Kirkshell Settings changes for the whole computer (languages,
    # automatic login, printing), after asking for an administrator's password
    system_file "$DEST/share/kirkshell-admin" /usr/local/lib/kirkshell/kirkshell-admin 755 "let Kirkshell Settings change the computer's settings"
    system_file "$DEST/share/org.kirkshell.admin.policy" /usr/share/polkit-1/actions/org.kirkshell.admin.policy 644 "let Kirkshell Settings change the computer's settings"

    theme
    login_screen
    forget_maximized
    titlebars
    tray
    check_config

    # Already in Kirkshell (an update): use the new version straight away
    if in_kirkshell; then
        hyprctl reload >/dev/null 2>&1
        systemctl --user try-restart kirkshell-shell.service kirkshell-idle.service 2>/dev/null
        # title bars made ready again by themselves when Hyprland is updated
        systemctl --user start kirkshell-titlebars.path kirkshell-titlebars.timer 2>/dev/null
        # colors and window buttons for GTK and GNOME-style apps
        systemctl --user start kirkshell-gtk.service 2>/dev/null
        # older apps' tray icons: Kirkshell's own way now, not Plasma's
        systemctl --user stop plasma-xembedsniproxy.service 2>/dev/null
        systemctl --user restart kirkshell-xembed-tray.service 2>/dev/null
    fi

    finished
}

# Is SDDM what shows the login screen?
uses_sddm() {
    [ -x /usr/bin/sddm-greeter-qt6 ] || return 1
    case $(readlink -f /etc/systemd/system/display-manager.service) in */sddm.service) return 0 ;; *) return 1 ;; esac
}

# folder_sums FOLDER: what is in it, to compare (all but theme.conf.user,
# which is yours)
folder_sums() {
    (cd "$1" 2>/dev/null && find . -type f ! -name theme.conf.user -exec sha256sum {} + | LC_ALL=C sort -k 2)
}

# A login screen like the lock screen (a theme for SDDM). It is turned on
# once; after that, Kirkshell Settings > Appearance turns it on and off.
login_screen() {
    local tmp why switch=/etc/sddm.conf.d/zz-kirkshell-theme.conf
    uses_sddm || return 0
    tmp=$(mktemp -d) || return 0
    if ! "$DEST/bin/kirkshell-login-theme" "$tmp/kirkshell"; then
        rm -rf "$tmp"
        warn "Could not put the login screen together; the one you have stays."
        return 0
    fi
    if [ "$(folder_sums "$tmp/kirkshell")" != "$(folder_sums /usr/share/sddm/themes/kirkshell)" ]; then
        sudo_note "make the login screen look like the lock screen"
        # (your own changes to it stay)
        if [ -f /usr/share/sddm/themes/kirkshell/theme.conf.user ]; then
            cp /usr/share/sddm/themes/kirkshell/theme.conf.user "$tmp/kirkshell/"
        fi
        # (put next to it, then in its place: there is always a whole one)
        sudo rm -rf /usr/share/sddm/themes/kirkshell.new &&
            sudo cp -R "$tmp/kirkshell" /usr/share/sddm/themes/kirkshell.new &&
            sudo chmod -R u=rwX,go=rX /usr/share/sddm/themes/kirkshell.new &&
            sudo rm -rf /usr/share/sddm/themes/kirkshell &&
            sudo mv /usr/share/sddm/themes/kirkshell.new /usr/share/sddm/themes/kirkshell ||
            warn "Could not write the login screen (/usr/share/sddm/themes/kirkshell)."
    fi
    rm -rf "$tmp"
    if [ "$THEME" = 1 ] && [ ! -e "$switch" ] && [ -f /usr/share/sddm/themes/kirkshell/Main.qml ]; then
        sudo_note "make the login screen look like the lock screen"
        if why=$(sudo /usr/local/lib/kirkshell/kirkshell-admin loginscreen on 2>&1); then
            info "The login screen looks like Kirkshell's lock screen now."
            info "To go back to the one you had: Kirkshell Settings > Appearance > Login screen."
        else
            # (not tried again at every update)
            sudo /usr/local/lib/kirkshell/kirkshell-admin loginscreen off >/dev/null 2>&1
            warn "The login screen stays as it is. $why"
        fi
    fi
}

# Window title bars (close, minimize, maximize) are a Hyprland plugin, built
# here for the Hyprland version you have; so is the small one for apps' own
# title bars and buttons. When Hyprland is updated, Kirkshell builds them
# again by itself (kirkshell-titlebars.service), ready for the next login.
# Run in a session whose Hyprland is from before an update, this builds
# them for the new one, and the session keeps the ones it has.
titlebars() {
    local tool=$DEST/bin/kirkshell-titlebars what=()
    # title bars turned off: just the minimize part
    grep -qs '"titleBars"[[:space:]]*:[[:space:]]*false' "$CONFIG_HOME/kirkshell/settings.json" && what=(minimize)
    "$tool" status "${what[@]}" >/dev/null 2>&1 && return 0
    if [ ${#what[@]} = 0 ] && ! "$tool" status titlebars >/dev/null 2>&1; then
        step "Building window title bars (takes a minute or two)"
    else
        step "Building the part for apps' own title bars and buttons"
    fi
    if ! QUIET=1 "$tool" build "${what[@]}" 2>&1 | sed 's/^/    /'; then
        if [ ${#what[@]} = 0 ] && ! "$tool" status titlebars >/dev/null 2>&1; then
            warn "Windows have no title bars until this works."
        fi
        "$tool" status minimize >/dev/null 2>&1 || warn "Apps' own title bars and buttons won't work until this does."
        warn "To try again, run: kirkshell titlebars build"
    fi
}

# Kirkshell used to tell KDE's apps that their windows were maximized, always,
# and they kept that for the next time in place of the window's size. Now they
# hear what is so, but would all open maximized once: take it out, once.
forget_maximized() {
    local file
    [ ! -e "$STATE/maximized-forgotten" ] || return 0
    if [ -d "$STATE/plugins" ]; then   # (Kirkshell was used here before)
        for file in "${STATE%/*}"/*staterc "$CONFIG_HOME"/*rc "$CONFIG_HOME/kdeglobals"; do
            if [ -f "$file" ] && grep -q ' Window-Maximized=true$' "$file"; then
                sed -i --follow-symlinks '/ Window-Maximized=true$/d' "$file"
            fi
        done
    fi
    mkdir -p "$STATE" && touch "$STATE/maximized-forgotten"
}

# Older apps' tray icons come into the panel through a small program, built
# here (and again by itself after an update changes it)
tray() {
    local tool=$DEST/bin/kirkshell-xembed-tray
    "$tool" status >/dev/null 2>&1 && return 0
    step "Building the part that shows older apps' tray icons"
    if ! "$tool" build 2>&1 >/dev/null | sed 's/^/    /'; then
        warn "Some older apps' icons don't show in the tray until this works."
        warn "To try again, run: kirkshell tray build"
    fi
}

# Hyprland checks the settings, your own file included
check_config() {
    local out
    command -v Hyprland >/dev/null || return 0
    [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -d "$XDG_RUNTIME_DIR" ] || return 0
    if ! out=$(Hyprland --verify-config --config "$DEST/hypr/hyprland.lua" 2>&1); then
        warn "Hyprland found a problem in the settings:"
        printf '%s\n' "$out" | sed -n '/Config parsing result/,$p' | sed '1d;/^$/d;s/^/      /' >&2
        warn "If it is in $CONFIG_HOME/kirkshell/hyprland.lua, fix it there and run: kirkshell reload"
    fi
}

finished() {
    local cmd=kirkshell version
    case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) cmd="$HOME/.local/bin/kirkshell" ;; esac
    version=$(git -C "$DEST" log -1 --format='%h, %cs' 2>/dev/null)
    echo
    if [ "$ACTION" = update ]; then
        step "Kirkshell is up to date${version:+ ($version)}."
        return 0
    fi
    step "Kirkshell is installed${version:+ ($version)}."
    if systemctl is-enabled -q display-manager.service 2>/dev/null; then
        info "Log out, choose \"Kirkshell\" as the session on the login screen, and log in."
    else
        info "To start it, log in on a text console and type: kirkshell-session"
    fi
    info "Your own settings go in $CONFIG_HOME/kirkshell/"
    info "Update: $cmd update      Remove: $cmd uninstall"
}

# ---------------------------------------------------------------- Kirkus theme

theme() {
    if [ "$THEME" = 0 ]; then
        mkdir -p "$STATE" && touch "$STATE/no-theme"
        return 0
    fi
    rm -f "$STATE/no-theme"
    if [ -e /usr/share/color-schemes/KirkusDark.colors ] && [ ! -e "$STATE/theme-installed" ]; then
        :   # a kirkus computer: the theme is already there
    else
        get_theme || return 0
    fi
    apply_theme
    icons
    get_clock_font
    get_font && apply_font
}

# Download the Kirkus colors, icons, wallpaper, Konsole profile and font
# into ~/.local/share
get_theme() {
    local tmp src d latest share=$DATA_HOME
    # already the newest?
    latest=$(git ls-remote "$KIRKUS_URL" HEAD 2>/dev/null | awk '$2 == "HEAD" { print $1; exit }')
    if [ -n "$latest" ] && [ "$latest" = "$(cat "$STATE/theme-installed" 2>/dev/null)" ] &&
        [ -f "$share/color-schemes/KirkusDark.colors" ]; then
        return 0
    fi
    step "Getting the Kirkus theme"
    tmp=$(mktemp -d) || return 1
    src=$tmp/kirkus/overlay/installed/usr/share
    if ! git clone -q --depth 1 "$KIRKUS_URL" "$tmp/kirkus" 2>/dev/null || [ ! -f "$src/color-schemes/KirkusDark.colors" ]; then
        rm -rf "$tmp"
        warn "Could not download the Kirkus theme. Kirkshell still uses the Kirkus colors; run the update later to try again."
        return 1
    fi
    mkdir -p "$share/color-schemes" "$share/icons/hicolor/scalable/apps" "$share/wallpapers" "$share/konsole" "$share/fonts"
    cp -f "$src"/color-schemes/Kirkus*.colors "$share/color-schemes/"
    for d in kirkus kirkus-light; do
        if [ -d "$src/icons/$d" ]; then
            rm -rf "${share:?}/icons/$d" && cp -R "$src/icons/$d" "$share/icons/"
        fi
    done
    cp -f "$src"/icons/hicolor/scalable/apps/kirkus-*.svg "$share/icons/hicolor/scalable/apps/" 2>/dev/null
    if [ -d "$src/wallpapers/kirkus" ]; then
        rm -rf "${share:?}/wallpapers/kirkus" && cp -R "$src/wallpapers/kirkus" "$share/wallpapers/"
    fi
    cp -f "$src"/konsole/kirkus.* "$share/konsole/" 2>/dev/null
    if [ -d "$src/fonts/kirkus" ]; then
        rm -rf "${share:?}/fonts/kirkus" && cp -R "$src/fonts/kirkus" "$share/fonts/"
        cp -f "$src"/licenses/kirkus-fonts/* "$share/fonts/kirkus/" 2>/dev/null
        fc-cache -f "$share/fonts/kirkus" >/dev/null 2>&1
    fi
    mkdir -p "$STATE" && git -C "$tmp/kirkus" rev-parse HEAD >"$STATE/theme-installed"
    rm -rf "$tmp"
}

# Kirkshell's fonts: Google Sans, and DM Sans for the lock screen's clock (its
# light weight, which Kirkus's own copy doesn't have). Both come from Google
# Fonts (they are free, under the Open Font License, but not Arch packages)
# and go into ~/.local/share/fonts
GOOGLE_FONTS_URL=https://raw.githubusercontent.com/google/fonts/main/ofl
have_google_sans() { fc-list : family 2>/dev/null | grep -c '^Google Sans\(,\|$\)' >/dev/null; }

# fetch_font FROM FOLDER FILE...: get these files of a font, and its license
fetch_font() {
    local from=$GOOGLE_FONTS_URL/$1 dir=$DATA_HOME/fonts/$2 name url
    shift 2
    mkdir -p "$dir"
    for name in "$@" OFL.txt; do
        url=${name//[/%5B}; url=${url//]/%5D}; url=${url//,/%2C}
        if ! curl -fsSL --retry 2 -o "$dir/$name.part" "$from/$url" || [ ! -s "$dir/$name.part" ]; then
            return 1
        fi
        mv -f "$dir/$name.part" "$dir/$name"
    done
    # (all of the fonts folder: a folder added in the same second as the last
    # look at it would never be noticed)
    fc-cache -f "$DATA_HOME/fonts" >/dev/null 2>&1
    return 0
}

get_font() {
    if [ -s "$DATA_HOME/fonts/google-sans/GoogleSans[GRAD,opsz,wght].ttf" ] || have_google_sans; then
        return 0
    fi
    step "Getting the Google Sans font"
    if ! fetch_font googlesans google-sans 'GoogleSans[GRAD,opsz,wght].ttf' 'GoogleSans-Italic[GRAD,opsz,wght].ttf'; then
        warn "Could not download the Google Sans font; run the update later to try again."
        return 1
    fi
}

get_clock_font() {
    if [ -s "$DATA_HOME/fonts/dm-sans/DMSans[opsz,wght].ttf" ]; then return 0; fi
    step "Getting the lock screen's font (DM Sans)"
    fetch_font dmsans dm-sans 'DMSans[opsz,wght].ttf' ||
        warn "Could not download the DM Sans font for the lock screen's clock; run the update later to try again."
}

# Google Sans for apps and the desktop, where the font is still KDE's
# default (Noto Sans), keeping its size; as Kirkshell Settings > Appearance
# sets fonts
apply_font() {
    local own size key
    command -v kwriteconfig6 >/dev/null && command -v kreadconfig6 >/dev/null || return 0
    have_google_sans || return 0
    own=$(kreadconfig6 --file kdeglobals --group General --key font)
    case ${own%%,*} in
        ""|"Noto Sans") ;;
        *) return 0 ;;
    esac
    size=$(cut -d, -f2 <<<"$own"); [[ $size =~ ^[0-9]+(\.[0-9]+)?$ ]] || size=10
    backup kdeglobals
    for key in "General font" "General menuFont" "General toolBarFont" "WM activeFont"; do
        kwriteconfig6 --file kdeglobals --group "${key% *}" --key "${key#* }" --notify -- "Google Sans,$size,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
    done
    kwriteconfig6 --file kdeglobals --group General --key smallestReadableFont --notify -- \
        "Google Sans,$(awk -v s="$size" 'BEGIN { s -= 2; print (s < 6 ? 6 : s) }'),-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
    dbus-send --session --type=signal /KDEPlatformTheme org.kde.KDEPlatformTheme.refreshFonts 2>/dev/null
    info "Switched the font to Google Sans. Change it any time in Kirkshell Settings > Appearance."
}

# ini_value FILE GROUP KEY: a setting from one KDE config file
ini_value() {
    [ -r "$1" ] || return 0
    awk -v group="[$2]" -v want="$3" '
        /^\[/ { inside = ($0 == group); next }
        inside {
            i = index($0, "=")
            if (i) {
                key = substr($0, 1, i - 1); sub(/[ \t]+$/, "", key); sub(/\[\$[a-z]+\]$/, "", key)
                if (key == want) { print substr($0, i + 1); exit }
            }
        }' "$1"
}

# backup NAME: keep a copy of ~/.config/NAME before changing it
backup() {
    case " $BACKED_UP " in *" $1 "*) return 0 ;; esac
    BACKED_UP="$BACKED_UP $1"
    [ -e "$CONFIG_HOME/$1" ] || return 0
    [ -n "$BACKUP" ] || BACKUP=$STATE/backup-$(date +%Y%m%d-%H%M%S)
    # (what is in it, even if it is a link to a file elsewhere)
    mkdir -p "$BACKUP" && cp -aL "$CONFIG_HOME/$1" "$BACKUP/$1"
}

# The accent color to start with: purple (Kirkshell Settings > Appearance has
# others)
ACCENT=155,110,243

# apply_colors FILE ACCENT: put a color scheme, with an accent color worked
# into it, into kdeglobals, with the code of Kirkshell Settings > Appearance
apply_colors() {
    local file new=$STATE/kdeglobals
    : >"$new" && file=$(readlink -f "$CONFIG_HOME/kdeglobals") || return 1
    QML_XHR_ALLOW_FILE_READ=1 QML_XHR_ALLOW_FILE_WRITE=1 timeout 20 \
        /usr/lib/qt6/bin/qml --apptype core "$DEST/share/kirkshell-colors.qml" -- \
        "$file" "$1" "$(sha1sum <"$1" | cut -d' ' -f1)" "$2" "$new" >/dev/null 2>&1 || return 1
    if [ -e "$file" ]; then chmod --reference="$file" "$new"; fi
    mv -f "$new" "$file"
}

# copy_scheme FILE: only the color scheme, if that doesn't work
copy_scheme() {
    awk '/^\[/ { group = substr($0, 2, length($0) - 2); next }
         /=/ && group != "General" && group != "" {
             i = index($0, "="); printf "%s\t%s\t%s\n", group, substr($0, 1, i - 1), substr($0, i + 1)
         }' "$1" |
    while IFS=$'\t' read -r group key value; do
        case $group in
            *"]["*) kwriteconfig6 --file kdeglobals --group "${group%%]*}" --group "${group#*[}" --key "$key" "$value" ;;
            *) kwriteconfig6 --file kdeglobals --group "$group" --key "$key" "$value" ;;
        esac
    done
}

# Switch KDE apps (and so Kirkshell) to the Kirkus colors (dark, with a purple
# accent color), icons and Konsole profile, but only where they are still on
# KDE's defaults (or on Kirkus)
apply_theme() {
    local scheme="" f own accent recolor=1 changed=""
    command -v kwriteconfig6 >/dev/null && command -v kreadconfig6 >/dev/null || return 0
    for f in "$DATA_HOME/color-schemes/KirkusDark.colors" /usr/share/color-schemes/KirkusDark.colors; do
        if [ -f "$f" ]; then scheme=$f; break; fi
    done
    [ -n "$scheme" ] || return 0
    mkdir -p "$STATE" "$CONFIG_HOME"

    own=$(ini_value "$CONFIG_HOME/kdeglobals" General ColorScheme)
    [ -n "$own" ] || own=$(ini_value "$CONFIG_HOME/kdedefaults/kdeglobals" General ColorScheme)
    [ -n "$own" ] || own=$(ini_value /etc/xdg/kdeglobals General ColorScheme)
    accent=$(kreadconfig6 --file kdeglobals --group General --key AccentColor)
    case ${own:-Breeze} in
        KirkusDark)
            # only the accent color, if none was ever picked (looked at once:
            # after that, having none is a choice too)
            if [ -n "$accent" ] || [ -e "$STATE/accent-set" ]; then recolor=""; fi ;;
        Breeze|BreezeLight|BreezeClassic|BreezeDark) ;;
        *)
            # a color scheme picked by hand: leave the whole look alone
            touch "$STATE/accent-set"
            [ "$ACTION" = update ] || [ "$own" = KirkusLight ] ||
                info "Kept your color scheme ($own). For Kirkshell's colors, pick Light or Dark in Kirkshell Settings > Appearance."
            return 0 ;;
    esac
    if [ -n "$recolor" ]; then
        backup kdeglobals
        apply_colors "$scheme" "${accent:-$ACCENT}" || copy_scheme "$scheme"
        # (last, so that apps are told)
        kwriteconfig6 --file kdeglobals --group General --key ColorScheme --notify KirkusDark
        kwriteconfig6 --file kdeglobals --group General --key AccentColor --notify "${accent:-$ACCENT}"
        if [ "$own" = KirkusDark ]; then changed="accent"; else changed="colors"; fi
    fi
    touch "$STATE/accent-set"

    # (until Conflux is there: see icons)
    case $(kreadconfig6 --file kdeglobals --group Icons --key Theme) in
        ""|breeze|breeze-dark)
            if [ ! -e "$STATE/icons-set" ] &&
                { [ -d "$DATA_HOME/icons/kirkus" ] || [ -d /usr/share/icons/kirkus ]; }; then
                backup kdeglobals
                kwriteconfig6 --file kdeglobals --group Icons --key Theme --notify kirkus
                changed="$changed icons"
            fi ;;
    esac

    if [ -z "$(kreadconfig6 --file konsolerc --group 'Desktop Entry' --key DefaultProfile)" ] &&
        { [ -f "$DATA_HOME/konsole/kirkus.profile" ] || [ -f /usr/share/konsole/kirkus.profile ]; }; then
        backup konsolerc
        kwriteconfig6 --file konsolerc --group 'Desktop Entry' --key DefaultProfile kirkus.profile
        changed="$changed konsole"
    fi

    if [ -n "$changed" ]; then
        # tell running KDE apps
        dbus-send --session --type=signal /KGlobalSettings org.kde.KGlobalSettings.notifyChange int32:0 int32:0 2>/dev/null
        tell_icons
        if [ "$changed" = accent ]; then
            info "The accent color is purple now, Kirkshell's default. Pick another any time in Kirkshell Settings > Appearance."
        else
            info "Switched KDE apps to the Kirkus theme. Change it any time in Kirkshell Settings > Appearance."
        fi
        [ -n "$BACKUP" ] && info "Your earlier settings are kept in $BACKUP"
    fi
    return 0
}

# Tell running KDE apps to load the icon theme: its name first, then once for
# each kind of icon, as System Settings does
tell_icons() {
    local i
    dbus-send --session --type=signal /KGlobalSettings org.kde.KGlobalSettings.notifyChange int32:4 int32:0 2>/dev/null
    for i in 0 1 2 3 4 5; do
        dbus-send --session --type=signal /KIconLoader org.kde.KIconLoader.iconChanged "int32:$i" 2>/dev/null
    done
}

# Kirkshell's icons: Conflux, by MoshiurRahmanAdib, from its own place on
# GitHub, with folders in the accent color (bin/kirkshell-icons). Used instead
# of KDE's and Kirkus's, which came with Kirkshell before. That is done once:
# after it, they only stay up to date, and only while they are in use.
icons() {
    local tool=$DEST/bin/kirkshell-icons own name windows accent conf=$CONFIG_HOME/qt6ct/qt6ct.conf
    command -v kwriteconfig6 >/dev/null && command -v kreadconfig6 >/dev/null || return 0
    own=$(kreadconfig6 --file kdeglobals --group Icons --key Theme)
    [ -n "$own" ] || own=$(ini_value "$CONFIG_HOME/kdedefaults/kdeglobals" Icons Theme)
    case $own in
        Conflux-Kirkshell-*) ;;
        ""|breeze|breeze-dark|kirkus|kirkus-light|Conflux*)
            if [ -e "$STATE/icons-set" ]; then return 0; fi
            case $(kreadconfig6 --file kdeglobals --group General --key ColorScheme) in
                ""|Kirkus*|Breeze*) ;;
                *) return 0 ;;   # a look of your own (see apply_theme)
            esac ;;
        *)
            # picked by hand
            if [ ! -e "$STATE/icons-set" ]; then
                mkdir -p "$STATE" && touch "$STATE/icons-set"
                info "Kept your icons ($own). Kirkshell's are Conflux now: see Kirkshell Settings > Appearance."
            fi
            return 0 ;;
    esac
    [ -e "$DATA_HOME/icons/Conflux-Kirkshell" ] || step "Getting the Conflux icons"
    windows=$(kreadconfig6 --file kdeglobals --group Colors:Window --key BackgroundNormal)
    accent=$(kreadconfig6 --file kdeglobals --group General --key AccentColor)
    [ -n "$accent" ] || accent=$(kreadconfig6 --file kdeglobals --group Colors:Selection --key BackgroundNormal)
    if ! "$tool" get; then
        warn "Could not download the Conflux icons; run the update later to try again."
        return 1
    fi
    if ! name=$("$tool" theme "${windows:-dark}" "${accent:-$ACCENT}" 2>/dev/null); then
        warn "Could not set up the Conflux icons; run the update later to try again."
        return 1
    fi
    mkdir -p "$STATE" && touch "$STATE/icons-set"
    [ "$name" != "$own" ] || return 0
    backup kdeglobals
    kwriteconfig6 --file kdeglobals --group Icons --key Theme --notify -- "$name"
    # Without Plasma, apps take its name from qt6ct, 3 seconds after this
    # file changes
    if grep -qs '^icon_theme=' "$conf"; then
        sed -i --follow-symlinks "s/^icon_theme=.*/icon_theme=$name/" "$conf"
        if kirkshell_running; then sleep 4; fi
    fi
    tell_icons
    case $own in Conflux-Kirkshell-*) return 0 ;; esac
    info "The icons are Conflux now, by MoshiurRahmanAdib, with folders in your accent color."
    info "Pick others any time in Kirkshell Settings > Appearance."
}

# ---------------------------------------------------------------- remove

# home folders of the other accounts on this computer that have Kirkshell
others_using() {
    local home
    getent passwd | awk -F: -v me="$HOME" '$3 >= 1000 && $3 < 60000 && $6 != me { print $6 }' |
        while IFS= read -r home; do
            if sudo test -x "$home/.local/share/kirkshell/bin/kirkshell-start"; then echo "$home"; fi
        done
}

uninstall() {
    local units=$CONFIG_HOME/systemd/user portal=$CONFIG_HOME/xdg-desktop-portal/hyprland-portals.conf link
    in_kirkshell && die "You are using Kirkshell right now. Log out, press Ctrl+Alt+F3 on the login screen and log in there, then run: kirkshell uninstall"
    kirkshell_running && die "Kirkshell is still running on another screen. Log out of it first, then run this again."
    if [ ! -d "$DEST" ] && [ ! -e /usr/share/wayland-sessions/kirkshell.desktop ]; then
        info "Kirkshell is not installed."
        return 0
    fi
    if ! ask "Remove Kirkshell?"; then
        info "Nothing was removed. (To remove it without being asked, add --yes.)"
        return 0
    fi
    step "Removing Kirkshell"
    for link in "$units"/kirkshell-*; do
        if [ -L "$link" ]; then
            case $(readlink "$link") in "$DEST"/*) rm -f "$link" ;; esac
        fi
    done
    systemctl --user daemon-reload 2>/dev/null
    if [ -L "$HOME/.local/bin/kirkshell" ]; then rm -f "$HOME/.local/bin/kirkshell"; fi
    rm -f "$DATA_HOME/applications/kirkshell-settings.desktop" "$DATA_HOME/applications/kirkshell-displays.desktop"
    link=$CONFIG_HOME/menus/kirkshell-applications.menu
    if [ -L "$link" ]; then
        case $(readlink "$link") in "$DEST"/*) rm -f "$link" ;; esac
    fi
    if [ -f "$portal" ] && grep -q '^# Written by Kirkshell' "$portal"; then rm -f "$portal"; fi
    if [ -e /usr/share/wayland-sessions/kirkshell.desktop ] || [ -e /usr/local/bin/kirkshell-session ] ||
        [ -e /usr/lib/systemd/system-sleep/kirkshell-keyboard-wake ] || [ -e /usr/local/lib/kirkshell ] ||
        [ -e /usr/share/polkit-1/actions/org.kirkshell.admin.policy ] || [ -e /usr/share/sddm/themes/kirkshell ]; then
        sudo_note "remove Kirkshell from the login screen"
        if [ -n "$(others_using)" ]; then
            info "Other accounts on this computer use Kirkshell too, so it stays on the login screen."
        else
            # (the login screen you had before comes back, and nobody is
            # logged straight in to Kirkshell anymore)
            sudo rm -f /etc/sddm.conf.d/zz-kirkshell-theme.conf /etc/sddm.conf.d/kirkshell-autologin.conf &&
                sudo rm -rf /usr/share/sddm/themes/kirkshell /usr/share/sddm/themes/kirkshell.new /var/lib/kirkshell/login
            sudo rmdir /var/lib/kirkshell 2>/dev/null
            sudo rm -f /usr/share/wayland-sessions/kirkshell.desktop /usr/local/bin/kirkshell-session \
                /usr/lib/systemd/system-sleep/kirkshell-keyboard-wake /usr/local/lib/kirkshell/kirkshell-admin \
                /usr/share/polkit-1/actions/org.kirkshell.admin.policy ||
                warn "Could not remove the login screen entry (/usr/share/wayland-sessions/kirkshell.desktop)."
            sudo rmdir /usr/local/lib/kirkshell 2>/dev/null
        fi
    fi
    # the look of GTK and GNOME-style apps, and Kate's
    if [ -x "$DEST/bin/kirkshell-gtk" ]; then "$DEST/bin/kirkshell-gtk" off; fi
    rm -f "$CONFIG_HOME/gtk-3.0/kirkshell.css" "$CONFIG_HOME/gtk-4.0/kirkshell.css" \
        "$DATA_HOME/org.kde.syntax-highlighting/themes/kirkshell-light.theme" \
        "$DATA_HOME/org.kde.syntax-highlighting/themes/kirkshell-dark.theme"
    if [ -f "$DEST/quickshell/shell.qml" ]; then rm -rf "$DEST"; fi
    rm -f "$STATE/theme-installed" "$STATE/no-theme" "$STATE/accent-set" "$STATE/icons-set" "$STATE/kdeglobals" \
        "$STATE/maximized-forgotten" "$STATE/window-sizes.json"
    # the window title bars, what they were built from, and the tray part
    rm -rf "$STATE/plugins" "${XDG_CACHE_HOME:-$HOME/.cache}/kirkshell/hyprland-plugins" "$STATE/xembed-tray"
    # the pictures made for light mode and the login screen
    rm -f "${XDG_CACHE_HOME:-$HOME/.cache}/kirkshell/kirkus-light.svg" \
        "${XDG_CACHE_HOME:-$HOME/.cache}/kirkshell/login-wallpaper.png" \
        "${XDG_CACHE_HOME:-$HOME/.cache}/kirkshell/login-picture.png"
    echo
    step "Kirkshell is removed."
    info "Kept: your settings ($CONFIG_HOME/kirkshell), the Kirkus theme files, the Conflux icons and the packages."
    if [ -d "$STATE" ] && [ -n "$(ls -A "$STATE" 2>/dev/null)" ]; then
        info "Copies of the KDE settings Kirkshell changed are in $STATE"
    fi
}

# ---------------------------------------------------------------- main

main() {
    set -uo pipefail
    ACTION=install STAGE=fetch BRANCH="" THEME="" YES=0 BACKUP="" BACKED_UP=""
    DEST=$HOME/.local/share/kirkshell
    CONFIG_HOME=${XDG_CONFIG_HOME:-$HOME/.config}
    DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}
    STATE=${XDG_STATE_HOME:-$HOME/.local/state}/kirkshell
    local pass=()

    while [ $# -gt 0 ]; do
        case $1 in
            --update) ACTION=update; pass+=("$1") ;;
            --uninstall) ACTION=uninstall ;;
            --branch) [ -n "${2:-}" ] || die "--branch needs a branch name."; BRANCH=$2; shift ;;
            --branch=*) BRANCH=${1#*=} ;;
            --no-theme) THEME=0; pass+=("$1") ;;
            --theme) THEME=1; pass+=("$1") ;;
            --yes|-y) YES=1; pass+=("$1") ;;
            --configure) STAGE=configure ;;
            -h|--help) usage; return 0 ;;
            *) usage >&2; die "Unknown option: $1" ;;
        esac
        shift
    done
    if [ -z "$THEME" ]; then
        if [ -e "$STATE/no-theme" ]; then THEME=0; else THEME=1; fi
    fi

    preflight
    if [ "$ACTION" = uninstall ]; then
        uninstall
    elif [ "$STAGE" = configure ]; then
        # packages this version added (the version that downloaded it
        # didn't know them)
        packages
        configure
    else
        packages
        fetch
        # carry on with the version just downloaded
        exec bash "$DEST/install.sh" --configure "${pass[@]}"
    fi
}

