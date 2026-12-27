# How much work Kirkshell is for the computer: the time the shell and Hyprland
# keep a processor busy, and how much of the screen is drawn again, while
# nothing happens, as you switch windows, as a title changes (a page loading, a
# song) and as pop-ups open and close. A script for run.sh:
#   bash tests/session/run.sh tests/session/work.sh
# Run it before and after a change, on a computer that does little else. (With
# LIKE=~ it has your colors, icons and fonts, as run.sh says.) Without a
# graphics card, drawing takes the processor far longer than on a real
# computer: compare the numbers, and don't take them for the real ones.
# shellcheck shell=bash
# shellcheck disable=SC2154  # ("hyprland", from run.sh)

# busy PID: how long it has kept a processor busy, with all its threads (ms)
busy() { cat /proc/"$1"/task/*/schedstat 2>/dev/null | awk '{ time += $1 } END { printf "%d", time / 1e6 }'; }

measure() {   # measure WHAT SECONDS [COMMAND...]: while COMMAND runs, if there is one
    local what=$1 seconds=$2 shell compositor frames
    shift 2
    shell=$(busy "$shell_pid") compositor=$(busy "$hyprland_pid") frames=$(wc -l <"$OUT/frames")
    [ $# = 0 ] || "$@" &
    sleep "$seconds"
    awk -v what="$what" -v s="$seconds" -v shell="$(($(busy "$shell_pid") - shell))" \
        -v compositor="$(($(busy "$hyprland_pid") - compositor))" -v before="$frames" '
        NR > before { drawn += $2 }
        END { printf "%-24s %8.1f %12.1f %12.1f\n", what, shell / s, compositor / s, drawn }' "$OUT/frames"
}

address() {
    hyprctl clients | awk -v class="$1" '/^Window / { address = "0x" $2 } $1 == "class:" && $2 == class { print address }' | head -1
}
there() { [ -n "$(address "$1")" ]; }

switch() {
    local class
    for class in konsole dolphin konsole dolphin konsole dolphin konsole dolphin konsole dolphin; do
        hyprctl dispatch "hl.dsp.focus({ window = 'address:$(address org.kde.$class)' })" >/dev/null
        sleep 0.8
    done
}
popups() {
    local name
    for name in launcher quick calendar volume; do
        ipc shell toggle "$name" >/dev/null; sleep 1.2
        ipc shell closePopups >/dev/null; sleep 0.8
    done
}

shell_pid=$(pgrep -P $$ -x qs)
hyprland_pid=$(pgrep -P "$hyprland" -x Hyprland)
app konsole
app dolphin
wait_for 20 there org.kde.konsole && wait_for 20 there org.kde.dolphin || echo "Konsole and Dolphin didn't open: see $OUT/apps.log" >&2
sleep 10   # (everything that starts with the session is done)

echo "                            shell     Hyprland   whole screens"
echo "                            (ms of work a second)        drawn"
measure "nothing happens" 10
measure "switching windows" 8.5 switch
measure "pop-ups" 8.5 popups

# (a window with a new title ten times a second)
cat >"$HOME/titles.qml" <<'END'
import QtQuick
Window {
    id: root
    property int n: 0
    title: "Title " + n
    width: 600; height: 400; visible: true; color: "gray"
    Timer { interval: 100; repeat: true; running: true; onTriggered: root.n++ }
}
END
app /usr/lib/qt6/bin/qml "$HOME/titles.qml"
wait_for 10 there org.qt-project.qml || echo "The window with the titles didn't open: see $OUT/apps.log" >&2
sleep 3
measure "titles, 10 a second" 8
