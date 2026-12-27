#!/bin/bash
# Tests for Kirkshell's login screen (share/sddm, a theme for SDDM): that
# bin/kirkshell-login-theme puts all of it together, that it only uses what it
# has (it shares files with the lock screen), and, where SDDM is installed,
# what it does in SDDM's own login program, without a screen.
#   bash tests/login-screen-test.sh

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

export HOME=$tmp/home
unset XDG_DATA_HOME
data=$HOME/.local/share
theme=$tmp/theme

# --- put together, with an account's fonts and bird
font=$(fc-match -f '%{file}' sans 2>/dev/null)
[ -s "$font" ] || font=$here/README.md
mkdir -p "$data/fonts/dm-sans" "$data/fonts/google-sans" "$data/icons/hicolor/scalable/apps"
cp "$font" "$data/fonts/dm-sans/DMSans[opsz,wght].ttf"
cp "$font" "$data/fonts/google-sans/GoogleSans[GRAD,opsz,wght].ttf"
echo "a license" >"$data/fonts/dm-sans/OFL.txt"
cat >"$data/icons/hicolor/scalable/apps/kirkus-mark.svg" <<'EOF'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
  <style>.ColorScheme-Text { color: #eeeeee; } .back\slash { }</style>
  <path class="ColorScheme-Text" fill="currentColor" d="M 0 0 H 64 V 64 Z"/>
  <path fill="#ff7700" d="M 0 0 H 9 V 9 Z"/>
</svg>
EOF
"$here/bin/kirkshell-login-theme" "$theme"
check "put together" 0 $?
for file in Main.qml Account.qml Theme.qml SignIn.qml LineIcon.qml lineicons.js signin.js contrast.js qmldir \
    metadata.desktop theme.conf fonts/DMSans.ttf fonts/DMSans-OFL.txt fonts/GoogleSans.ttf; do
    check "$file is there" yes "$([ -s "$theme/$file" ] && echo yes || echo no)"
done
check "the bird is one line of theme.conf" 1 "$(grep -c '^bird="<svg .*</svg> "$' "$theme/theme.conf")"
check "the bird's quotes are escaped" 0 "$(sed -n 's/^bird="\(.*\)"$/\1/p' "$theme/theme.conf" | sed 's/\\\\//g; s/\\"//g' | grep -c '["\\]')"

"$here/bin/kirkshell-login-theme" "$theme" 2>/dev/null
check "not into a folder with something in it" 2 $?
"$here/bin/kirkshell-login-theme" 2>/dev/null
check "not without a folder" 2 $?
mv "$data" "$tmp/data-aside"
"$here/bin/kirkshell-login-theme" "$tmp/plain"
check "without fonts and a bird" 0 $?
check "without fonts and a bird: it is whole too" yes "$([ -s "$tmp/plain/Main.qml" ] && [ -s "$tmp/plain/theme.conf" ] && echo yes)"

# --- it only uses what it has
# names PATTERN FILE...: what comes after "PATTERN." in the files
names() {
    local what=$1
    shift
    sed 's|^ *//.*||' "$@" | grep -o "\b$what\.[A-Za-z][A-Za-z0-9]*" | cut -d. -f2 | sort -u
}
shared=("$theme/SignIn.qml" "$theme/LineIcon.qml" "$theme/lineicons.js")
own=("$theme/Main.qml" "$theme/Account.qml")
for name in $(names Theme "${shared[@]}" "${own[@]}"); do
    check "Theme.qml has $name" yes "$(grep -Eq "(property [A-Za-z]+|function) $name\b" "$theme/Theme.qml" && echo yes || echo no)"
done
for name in $(names Look "${shared[@]}" "${own[@]}"); do
    check "signin.js has $name" yes "$(grep -Eq "^function $name\(" "$theme/signin.js" && echo yes || echo no)"
done
# (what the monitors share: SDDM keeps only what is in theme.conf already,
# and has some names of its own)
for name in $(names config "${own[@]}"); do
    check "theme.conf has $name" yes "$(grep -q "^$name=" "$theme/theme.conf" && echo yes || echo no)"
    case $name in
        keys|value|insert|clear|contains|size|count|isEmpty|freeze|objectName) check "a name of our own" "" "$name" ;;
    esac
done
check "the shared files use nothing else of the shell" "" \
    "$(cat "${shared[@]}" | sed 's|^ *//.*||' | grep -E '^import (qs|Quickshell)|\b(Settings|User|Ui|Icons)\.')"
for file in $(sed -n 's/^import "\([^"]*\)".*/\1/p; s/.*FontLoader { source: "\([^"]*\)".*/\1/p' "$theme"/*.qml | sort -u); do
    check "$file is part of it" yes "$([ -s "$theme/$file" ] && echo yes || echo no)"
done

# --- in SDDM's login program
greeter=$(command -v sddm-greeter-qt6)
if [ -z "$greeter" ]; then
    echo "(SDDM isn't installed: not tried in its login program)"
    echo "$checks checks, $failed failed"
    [ "$failed" = 0 ]
    exit
fi

# The looks of alice (her own), bob (broken) and carol (none yet)
mkdir -p "$tmp/looks/alice" "$tmp/looks/bob"
printf '[General]\n%s\n' 'accent="#f2a93b"
accentText="#000000"
time="HH:mm"
date="dddd, d MMMM"
locale="de_DE"
font="Google Sans"
scales="DP1=1.5 HDMI1=2"
wallpaper=""
picture="ab12"' >"$tmp/looks/alice/look.conf"
printf '[General]\n%s\n' 'accent="red"
time="never"
date=""
locale="../x"
scales="much"
picture=""' >"$tmp/looks/bob/look.conf"
echo "looks=$tmp/looks" >"$theme/theme.conf.user"
sed -i 's/^MainScript=.*/MainScript=Test.qml/' "$theme/metadata.desktop"
cat >"$theme/Test.qml" <<'EOF'
import QtQuick

Main {
    id: main

    component Someone: Account {
        index: 0
        realName: ""
        homeDir: "/home/" + name
        icon: "file:///usr/share/sddm/faces/.face.icon"
        visible: false
    }
    Someone { id: alice; name: "alice"; realName: "Alice Example" }
    Someone { id: bob; name: "bob" }
    Someone { id: carol; name: "carol"; icon: "file:///home/carol/.face.icon" }

    function check(what, expected, got) {
        console.log((String(expected) === String(got) ? "ok: " : "FAIL: ") + what
                    + (String(expected) === String(got) ? "" : " (expected: " + expected + ", got: " + got + ")"));
    }

    function looks() {
        const day = new Date(2026, 11, 24);
        check("alice's name", "Alice Example", alice.title);
        check("alice's accent color", "#f2a93b", alice.accent);
        check("alice's color on it", "#000000", alice.accentText);
        check("alice's clock", "HH:mm", alice.timeFormat);
        check("alice's date, in her language", "Donnerstag, 24 Dezember", alice.dateText(day));
        check("alice's picture is the one handed over", true, /\/looks\/alice\/picture\.png$/.test(alice.picture));
        check("alice has no wallpaper", "", alice.source);
        check("alice's scale on DP-1", 1.5, alice.scaleOf("DP-1"));
        check("alice's scale on DP1", 1.5, alice.scaleOf("DP1"));
        check("alice's scale on HDMI-1", 2, alice.scaleOf("HDMI-1"));
        check("alice's scale on HDMI-A-1", 2, alice.scaleOf("HDMI-A-1"));
        check("alice's scale on a new monitor", 0, alice.scaleOf("DP-10"));
        check("bob's name", "bob", bob.title);
        for (const [who, name] of [[bob, "bob"], [carol, "carol"]]) {
            check(name + " gets purple", "#9b6ef3", who.accent);
            check(name + " gets white on it", "#ffffff", who.accentText);
            check(name + " gets a clock", true, /h/i.test(who.timeFormat));
            check(name + " gets a date", true, /24/.test(who.dateText(day)));
            check(name + " gets a font", "Google Sans", who.font);
            check(name + "'s monitors", 0, who.scaleOf("DP-1"));
        }
        check("bob doesn't get the gray picture for all", "", bob.picture);
        check("carol's own picture", "file:///home/carol/.face.icon", carol.picture);
    }

    function signingIn() {
        check("not a preview yet", false, preview);
        check("all desktops are there", sessionModel.rowCount(), sessions.length);
        pick(-1);
        check("another account: asks for its name", true, asking);
        submit();
        check("no name", "Type your user name first", config.hint);
        check("no name: SDDM isn't asked", false, config.busy === true);
        config.typedName = " alice ";
        submit();
        check("no password", "Press Enter again if there is no password", config.hint);
        check("no password: SDDM isn't asked", false, config.busy === true);
        submit();
        check("no password, again: SDDM is asked", true, config.busy);
        check("no hint then", "", config.hint);
        sddm.loginFailed();
        check("wrong: not busy anymore", false, config.busy);
        check("wrong: says so", "Incorrect password", config.error);
        config.password = "secret";
        submit();
        check("a password: SDDM is asked at once", true, config.busy);
        check("a password: the error goes", "", config.error);
        sddm.informationMessage(" The account is locked. ");
        sddm.loginFailed();
        check("the system's own words", "The account is locked.", config.error);
        check("the password is gone", "", config.password);
        config.password = "secret";
        submit();
        sddm.loginFailed();
        check("not the words from before", "Incorrect password", config.error);
        if (accounts.length > 0) {
            pick(0);
            check("an account is picked", 0, chosen);
            check("an account is picked: no name to type", false, asking);
            check("an account is picked: the error goes", "", config.error);
        }
    }

    function previewing() {
        check("a preview, with no SDDM behind it", true, preview);
        config.typedName = "alice";
        config.password = "secret";
        submit();
        check("a preview doesn't wait for an answer", false, config.busy);
    }

    Timer {
        interval: 200
        running: true
        onTriggered: { main.looks(); main.signingIn(); }
    }
    Timer {
        interval: 3300
        running: true
        onTriggered: {
            main.previewing();
            console.log("done");
            config.closing = true;
        }
    }
}
EOF
mkdir -p "$tmp/run" && chmod 700 "$tmp/run"
QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1 XDG_RUNTIME_DIR=$tmp/run LC_ALL=C.UTF-8 \
    timeout 20 "$greeter" --test-mode --theme "$theme" >"$tmp/greeter.log" 2>&1 </dev/null
check "SDDM's login program: went through" 1 "$(grep -c 'qml: done$' "$tmp/greeter.log")"
while IFS= read -r line; do
    checks=$((checks + 1))
    case $line in
        *"qml: ok: "*) ;;
        *"qml: FAIL: "*) failed=$((failed + 1)); echo "FAIL: ${line#*qml: FAIL: }" ;;
    esac
done < <(grep -E 'qml: (ok|FAIL): ' "$tmp/greeter.log")
check "SDDM's login program: no complaints about it" "" "$(grep -E "$theme|qrc:" "$tmp/greeter.log" | grep -v 'Loading ')"

echo "$checks checks, $failed failed"
[ "$failed" = 0 ]
