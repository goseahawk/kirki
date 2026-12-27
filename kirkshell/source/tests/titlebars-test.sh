#!/bin/bash
# Tests for "kirkshell titlebars": the title bars and the part for apps' own
# title bars and buttons (plugins/minimize). Where builds go, so that an
# update loads the new one without logging out; what happens when Hyprland
# is updated in a session (built ahead for the next login, while the session
# keeps what it has) or outside one (built as the session starts, waiting for
# the network); failures said once and tried again when something changes.
# With a pretend compiler, git, make, pacman and Hyprland.
#   bash tests/titlebars-test.sh

here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
pids=()
trap 'kill "${pids[@]}" 2>/dev/null; rm -rf -- "$tmp"' EXIT
checks=0
failed=0

check() {   # check WHAT EXPECTED ACTUAL
    checks=$((checks + 1))
    if [ "$2" != "$3" ]; then
        failed=$((failed + 1))
        printf 'FAIL: %s\n  expected: %s\n  got:      %s\n' "$1" "$2" "$3"
    fi
}

# A copy of Kirkshell (the script finds the plugin's source next to itself)
mkdir -p "$tmp/ks/bin" "$tmp/ks/plugins/minimize" "$tmp/bin" "$tmp/run" "$tmp/session-bin"
cp "$here/bin/kirkshell-titlebars" "$tmp/ks/bin/"
echo '// version 1' >"$tmp/ks/plugins/minimize/main.cpp"
tool=$tmp/ks/bin/kirkshell-titlebars

export XDG_STATE_HOME=$tmp/state XDG_CACHE_HOME=$tmp/cache XDG_CONFIG_HOME=$tmp/config PRETEND=$tmp/pretend
export XDG_RUNTIME_DIR=$tmp/run
export KIRKSHELL_HYPRLAND_PC=$tmp/hyprland.pc KIRKSHELL_HYPRLAND_VERSION_H=$tmp/version.h
export KIRKSHELL_PACMAN_LOCK=$tmp/db.lck KIRKSHELL_PACMAN_POLL=0.1 KIRKSHELL_RETRY_DELAYS="0 0 0"
# No Hyprland running yet (one running on this computer doesn't count)
export KIRKSHELL_RUNNING_HYPRLAND=
unset HYPRLAND_INSTANCE_SIGNATURE
export PATH=$tmp/bin:$PATH QUIET=1
mkdir -p "$PRETEND"
: >"$PRETEND/hyprctl"; : >"$PRETEND/notify"; : >"$PRETEND/git"; : >"$PRETEND/make"
dir=$XDG_STATE_HOME/kirkshell/plugins

# Hyprland, its development files, and a compiler that writes what it is
# asked to (or fails, with $PRETEND/fail)
printf '#!/bin/sh\n# pretend Hyprland 0.57.2\n' >"$tmp/bin/Hyprland"
hyprland() { printf 'Name: hyprland\nVersion: %s\n' "$1" >"$KIRKSHELL_HYPRLAND_PC"; }
commit() { echo "#define GIT_COMMIT_HASH \"$1\"" >"$KIRKSHELL_HYPRLAND_VERSION_H"; }
hyprland 0.57.2
commit c0ffee
cat >"$tmp/bin/g++" <<'EOF'
#!/bin/bash
[ -e "$PRETEND/fail" ] && { echo "main.cpp:1: error: pretend" >&2; exit 1; }
while [ $# -gt 0 ]; do
    [ "$1" = -o ] && { printf 'ELF built from %s\n' "$(cat "$PRETEND/source" 2>/dev/null)" >"$2"; shift; }
    shift
done
EOF
printf '#!/bin/sh\necho -I/pretend\n' >"$tmp/bin/pkg-config"
printf '#!/bin/sh\necho "${HYPRLAND_INSTANCE_SIGNATURE:-} $*" >>"$PRETEND/hyprctl"\n' >"$tmp/bin/hyprctl"
printf '#!/bin/sh\nshift 4\necho "$1" >>"$PRETEND/notify"\n' >"$tmp/bin/notify-send"
# The title bar plugin's source: its newest commit in $PRETEND/upstream;
# $PRETEND/offline holds how many more downloads fail
cat >"$tmp/bin/git" <<'EOF'
#!/bin/bash
echo "$*" >>"$PRETEND/git"
offline() {
    local n
    n=$(cat "$PRETEND/offline" 2>/dev/null || echo 0)
    [ "$n" -gt 0 ] || return 1
    echo $((n - 1)) >"$PRETEND/offline"
    echo "fatal: unable to access the source: Could not resolve host" >&2
}
upstream=$(cat "$PRETEND/upstream" 2>/dev/null || echo p1)
dir=.
[ "$1" = -C ] && { dir=$2; shift 2; }
case $1 in
    clone)
        offline && exit 128
        src=${!#}
        mkdir -p "$src/.git" "$src/hyprbars"
        echo "$upstream" >"$src/.git/HEAD"
        if [ -e "$PRETEND/hyprpm.toml" ]; then cp "$PRETEND/hyprpm.toml" "$src/hyprpm.toml"; fi ;;
    fetch)
        offline && exit 128
        ref=${!#}
        [ "$ref" = HEAD ] && ref=$upstream
        echo "$ref" >"$dir/.git/FETCH_HEAD" ;;
    checkout) cp "$dir/.git/FETCH_HEAD" "$dir/.git/HEAD" ;;
    rev-parse) cat "$dir/.git/HEAD" ;;
esac
EOF
cat >"$tmp/bin/make" <<'EOF'
#!/bin/bash
echo "$*" >>"$PRETEND/make"
[ -e "$PRETEND/make-fail" ] && { echo "barDeco.cpp:1: error: pretend" >&2; exit 2; }
printf 'hyprbars from %s\n' "$(cat "$2/../.git/HEAD")" >"$2/hyprbars.so"
EOF
chmod +x "$tmp/bin/"*
# A program named Hyprland to stand for a running session
cp "$(command -v sleep)" "$tmp/session-bin/Hyprland"

source_id() { sha256sum <"$tmp/ks/plugins/minimize/main.cpp" | cut -c1-16; }
files() { (cd "$dir" 2>/dev/null && find . -maxdepth 1 -name 'minimize*' ! -name '*.log' | sed 's|^\./||' | sort | paste -sd ' '); }
new_source() { echo "// version $1" >"$tmp/ks/plugins/minimize/main.cpp"; echo "$1" >"$PRETEND/source"; }
# The builds Hyprland loads (names and contents)
builds() { (cd "$dir" && find . -maxdepth 1 \( -name '*.so' -o -name '*.version' \) -exec sha256sum {} + | sort); }
next_files() { (cd "$dir/next" 2>/dev/null && find . -maxdepth 1 \( -name '*.so' -o -name '*.version' \) | sed 's|^\./||' | sort | paste -sd ' '); }
reloads() { grep -cx "$1 reload" "$PRETEND/hyprctl"; }
said() { paste -sd '|' "$PRETEND/notify"; }
runs() { grep -c . "$PRETEND/$1"; }

# A Hyprland session: a program named Hyprland, and the lock file Hyprland
# keeps (its pid first)
start_session() {   # start_session NAME
    mkdir -p "$tmp/run/hypr/$1"
    "$tmp/session-bin/Hyprland" 600 &
    pids+=("$!")
    printf '%s\nwayland-1\n' "$!" >"$tmp/run/hypr/$1/hyprland.lock"
    export HYPRLAND_INSTANCE_SIGNATURE=$1
}
stop_session() {   # (its lock file stays, as after a crash)
    local pid
    pid=$(head -n 1 "$tmp/run/hypr/$1/hyprland.lock")
    kill "$pid"
    wait "$pid" 2>/dev/null
}
# pacman puts in a new Hyprland: a new file in place of the old one (which a
# Hyprland running keeps as it is: it is kept here as running-Hyprland)
update_hyprland() {   # update_hyprland VERSION COMMIT
    mv -f "$tmp/bin/Hyprland" "$tmp/running-Hyprland"
    printf '#!/bin/sh\n# pretend Hyprland %s, %s\n' "$1" "$2" >"$tmp/bin/Hyprland"
    chmod +x "$tmp/bin/Hyprland"
    hyprland "$1"
    commit "$2"
}

# A first build
check "not built yet" "Apps' own title bars and buttons: not built yet; run: kirkshell titlebars build" \
    "$("$tool" status minimize)"
new_source 1
"$tool" build minimize
check "build: done" 0 "$?"
one=$(source_id)
check "the build is named after its source" "minimize-$one.so minimize.version" "$(files)"
check "what it was built for" "0.57.2|c0ffee $(stat -Lc '%s-%Y' "$tmp/bin/Hyprland")|source $one" \
    "$(paste -sd '|' "$dir/minimize.version")"
check "ready" "Apps' own title bars and buttons: ready" "$("$tool" status minimize)"
"$tool" build minimize
check "built already: the same files" "minimize-$one.so minimize.version" "$(files)"

# A Kirkshell update changes the plugin: a new file, so Hyprland loads it
# as it reloads its settings; the one it may still have loaded is put aside
new_source 2
two=$(source_id)
check "an update: out of date" "Apps' own title bars and buttons: built for another version; run: kirkshell titlebars build" \
    "$("$tool" status minimize)"
"$tool" build minimize
check "an update: a new file, the old one put aside" "minimize-$two.so minimize-old.so minimize.version" "$(files)"
check "an update: that file is the new build" "ELF built from 2" "$(cat "$dir/minimize-$two.so")"
check "an update: the old one is the one before" "ELF built from 1" "$(cat "$dir/minimize-old.so")"
check "an update: the new source is noted" "source $two" "$(sed -n 3p "$dir/minimize.version")"

# The build fails: what there was stays
new_source 3
touch "$PRETEND/fail"
"$tool" build minimize 2>/dev/null
check "a failed build says so" 1 "$?"
check "a failed build leaves the files" "minimize-$two.so minimize-old.so minimize.version" "$(files)"
check "a failed build leaves the version" "source $two" "$(sed -n 3p "$dir/minimize.version")"
rm -f "$PRETEND/fail"

# A build from before the files were named after their source
mv -f "$dir/minimize-$two.so" "$dir/minimize.so"
mv -f "$dir/minimize-old.so" "$tmp/ignored.so"
"$tmp/ks/bin/kirkshell-titlebars" check
check "an older build for this Hyprland is kept at login" "minimize.so minimize.version" "$(files)"
three=$(source_id)
"$tool" build minimize
check "an older build is put aside for the new one" "minimize-$three.so minimize-old.so minimize.version" "$(files)"
check "that is the older build" "ELF built from 2" "$(cat "$dir/minimize-old.so")"

# Built again from the same source: the same file, nothing put aside
mv -f "$dir/minimize-old.so" "$tmp/ignored.so"
"$tool" rebuild minimize
check "rebuilt: the same file" "minimize-$three.so minimize.version" "$(files)"

# Hyprland updated outside a session: at login the build for the old one is
# put aside (it would not load), and built again in the session
"$tool" check
check "check: built for this Hyprland, kept" "minimize-$three.so minimize.version" "$(files)"
hyprland 0.58.0
check "Hyprland updated: out of date" "Apps' own title bars and buttons: built for another version; run: kirkshell titlebars build" \
    "$("$tool" status minimize)"
"$tool" check
check "check: says so" 1 "$?"
check "check: a build for another Hyprland is put aside" "minimize-$three.so minimize.version.old" "$(files)"
check "then not built" "Apps' own title bars and buttons: not built yet; run: kirkshell titlebars build" \
    "$("$tool" status minimize)"
echo '{ "titleBars": false }' | install -D /dev/stdin "$XDG_CONFIG_HOME/kirkshell/settings.json"
start_session one
export KIRKSHELL_RUNNING_HYPRLAND=$tmp/bin/Hyprland
"$tool" session
check "in the session: built again" "Apps' own title bars and buttons: ready" "$("$tool" status minimize)"
check "and Hyprland reloads its settings, so it loads it" "one reload" "$(tail -n 1 "$PRETEND/hyprctl")"
check "for the new Hyprland" "0.58.0" "$(head -n 1 "$dir/minimize.version")"
check "title bars turned off: not built" 0 "$(runs make)"

# With title bars: the plugin's newest source, or the version made for the
# Hyprland installed (hyprpm.toml)
rm -f "$XDG_CONFIG_HOME/kirkshell/settings.json"
"$tool" build
check "title bars: built" "hyprbars from p1" "$(cat "$dir/hyprbars.so")"
check "title bars: what they were built for" "0.58.0" "$(head -n 1 "$dir/hyprbars.version")"
printf 'commit_pins = [\n    ["c0ffee", "pinned"],\n]\n' >"$PRETEND/hyprpm.toml"
cp "$PRETEND/hyprpm.toml" "$XDG_CACHE_HOME/kirkshell/hyprland-plugins/hyprpm.toml"
"$tool" rebuild titlebars
check "title bars: the version made for this Hyprland" "hyprbars from pinned" "$(cat "$dir/hyprbars.so")"
rm -f "$PRETEND/hyprpm.toml" "$XDG_CACHE_HOME/kirkshell/hyprland-plugins/hyprpm.toml"
"$tool" rebuild titlebars

# Arch builds Hyprland again, same version, in the session: pacman puts the
# new program in place, while the session's Hyprland goes on running the old
# one. Once pacman is done, both are built for the new one, ahead, and the
# session keeps what it has.
before=$(builds)
reloaded=$(reloads one)
update_hyprland 0.58.0 c0ffee
printf '# built again\n' >>"$tmp/bin/Hyprland"
export KIRKSHELL_RUNNING_HYPRLAND=$tmp/running-Hyprland
touch "$KIRKSHELL_PACMAN_LOCK"
"$tool" session &
session=$!
sleep 0.5
check "pacman not done: waits" "waiting|" "$(kill -0 "$session" 2>/dev/null && echo waiting)|$(next_files)"
rm -f "$KIRKSHELL_PACMAN_LOCK"
wait "$session"
check "after the update: done" 0 "$?"
check "built ahead, into next/" "hyprbars.so hyprbars.version minimize-$three.so minimize.version" "$(next_files)"
check "for the new Hyprland program" "0.58.0|c0ffee $(stat -Lc '%s-%Y' "$tmp/bin/Hyprland")" \
    "$(head -n 2 "$dir/next/hyprbars.version" | paste -sd '|')"
check "the session's builds are as they were" "$before" "$(builds)"
check "the session's Hyprland isn't reloaded" "$reloaded" "$(reloads one)"
check "nothing said" "" "$(said)"
check "status: ready (for the next login)" "Apps' own title bars and buttons: ready|Title bars: ready" \
    "$("$tool" status | paste -sd '|')"
"$tool" build
check "build: nothing to do" "$before" "$(builds)"

# Logging out and in: moved in before Hyprland starts
stop_session one
export KIRKSHELL_RUNNING_HYPRLAND=
"$tool" check
check "login: moved in" "0.58.0|c0ffee $(stat -Lc '%s-%Y' "$tmp/bin/Hyprland")" \
    "$(head -n 2 "$dir/hyprbars.version" | paste -sd '|')"
check "login: the title bars built ahead" "hyprbars from p1" "$(cat "$dir/hyprbars.so")"
check "login: the other part too" "$(head -n 2 "$dir/hyprbars.version" | paste -sd '|')|source $three" \
    "$(paste -sd '|' "$dir/minimize.version")"
check "login: nothing left in next/" "" "$(next_files)"
start_session two
export KIRKSHELL_RUNNING_HYPRLAND=$tmp/bin/Hyprland
made=$(runs make)
"$tool" session
check "the new session: nothing to do" "0|$made" "$(reloads two)|$(runs make)"
check "the new session: nothing said" "" "$(said)"

# Hyprland updated outside a session, and just after login the network is
# not up yet: tried again until it is, each part loaded as it is done
stop_session two
export KIRKSHELL_RUNNING_HYPRLAND=
update_hyprland 0.58.1 beef
"$tool" check
start_session three
export KIRKSHELL_RUNNING_HYPRLAND=$tmp/bin/Hyprland
echo 2 >"$PRETEND/offline"
: >"$PRETEND/git"
"$tool" session
check "at login: built" 0 "$?"
check "the network came up on the third try" 3 "$(grep -c '^clone\|fetch' "$PRETEND/git")"
check "at login: ready" "Apps' own title bars and buttons: ready|Title bars: ready" "$("$tool" status | paste -sd '|')"
check "said they are coming" "Setting up window title bars" "$(said)"
check "loaded each part as it was done" 2 "$(reloads three)"
check "not in an old session's place" 0 "$(reloads two)"

# A build that fails: said once, and only tried again once something it is
# made from changes
stop_session three
export KIRKSHELL_RUNNING_HYPRLAND=
update_hyprland 0.58.2 cafe
"$tool" check
start_session four
export KIRKSHELL_RUNNING_HYPRLAND=$tmp/bin/Hyprland
touch "$PRETEND/make-fail"
: >"$PRETEND/notify"; : >"$PRETEND/make"
"$tool" session 2>/dev/null
check "a failed build: says so" 1 "$?"
check "a failed build: said once" "Setting up window title bars|Window title bars could not be set up" "$(said)"
check "the other part still loaded" 1 "$(reloads four)"
"$tool" session 2>/dev/null
check "an hour later: not built again" 1 "$(runs make)"
check "an hour later: nothing said" "Setting up window title bars|Window title bars could not be set up" "$(said)"
"$tool" build titlebars 2>/dev/null
check "by hand: tried again anyway" 2 "$(runs make)"
echo p2 >"$PRETEND/upstream"
"$tool" session 2>/dev/null
check "a new plugin source: built again" 3 "$(runs make)"
check "still failing: not said again this session" 2 "$(grep -c . "$PRETEND/notify")"
rm -f "$PRETEND/make-fail"
echo p3 >"$PRETEND/upstream"
"$tool" session
check "fixed: built" "hyprbars from p3" "$(cat "$dir/hyprbars.so")"
check "fixed: loaded" 2 "$(reloads four)"

# Being built right now (the Settings page waits for it)
mv -f "$tmp/bin/Hyprland" "$tmp/running-Hyprland"
printf '#!/bin/sh\n# pretend Hyprland 0.58.3\n' >"$tmp/bin/Hyprland"
chmod +x "$tmp/bin/Hyprland"
hyprland 0.58.3
commit d00d
export KIRKSHELL_RUNNING_HYPRLAND=$tmp/running-Hyprland
exec 8>"$dir/.lock"
flock 8
check "being built: said" "Title bars: being set up" "$("$tool" status titlebars)"
"$tool" status titlebars >/dev/null
check "being built: exit 3" 3 "$?"
exec 8>&-
"$tool" status titlebars >/dev/null
check "not being built: exit 1" 1 "$?"

# Built by hand (or by the installer) in a session from before the update:
# ahead, for the next login; and if that login could not move them in, the
# session does
before=$(builds)
"$tool" build
check "by hand in an old session: built ahead" "0.58.3" "$(head -n 1 "$dir/next/hyprbars.version")"
check "by hand in an old session: the session's builds are as they were" "$before" "$(builds)"
reloaded=$(reloads four)
export KIRKSHELL_RUNNING_HYPRLAND=$tmp/bin/Hyprland
"$tool" session
check "moved in by the session" "0.58.3" "$(head -n 1 "$dir/hyprbars.version")"
check "and loaded" $((reloaded + 1)) "$(reloads four)"

# A pacman lock left from before the computer started: no waiting
touch -d '2001-01-01' "$KIRKSHELL_PACMAN_LOCK"
timeout 10 "$tool" session
check "an old pacman lock: no waiting" 0 "$?"
rm -f "$KIRKSHELL_PACMAN_LOCK"

echo "$checks checks, $failed failed"
[ "$failed" -eq 0 ]
