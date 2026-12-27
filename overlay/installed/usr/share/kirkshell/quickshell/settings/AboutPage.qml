import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
// kirkus: its version, and a way to its updates
import qs.kirkus

// About this computer: its name (which can be changed: hostnamectl, with an
// administrator's password), the system, Kirkshell's version and the
// hardware, and a button that copies it all (for asking for help).
SettingsPage {
    id: page

    title: "About"
    description: "This computer, and the software it runs."

    // what was read: { name, pretty, os, kernel, kirkshell, released,
    // hyprland, quickshell, vendor, model, cpu, cores, memory, disk, free, gpus }
    property var info: ({})
    property bool busy: false
    property string error: ""

    onShown: {
        error = "";
        if (!reader.running) reader.running = true;
    }

    function size(bytes) {
        const gb = bytes / 1e9;
        return gb >= 100 ? Math.round(gb) + " GB" : gb >= 10 ? gb.toFixed(0) + " GB" : gb.toFixed(1) + " GB";
    }
    // (memory comes in sizes that count in 1024s: 8 GB, not 8.6)
    function memorySize(bytes) {
        const gb = bytes / Math.pow(1024, 3);
        return (gb % 1 === 0 ? gb : gb.toFixed(1)) + " GB";
    }
    // "December 25, 2026, 6:04 PM", or "25 December 2026, 18:04", in your time zone
    function when(date) {
        const day = Settings.dateText(date, "MMMM d, yyyy").replace(/^(\d.*),/, "$1");
        return day + ", " + Qt.locale().toString(date, Settings.timeFormat(false));
    }
    readonly property string shownName: info.pretty ? info.pretty : info.name || ""
    readonly property var rows: {
        const r = [];
        const add = (label, value) => { if (value) r.push({ label: label, value: value }); };
        add("Computer", [info.vendor, info.model].filter(v => v).join(" "));
        add("Processor", info.cpu ? info.cpu + (info.cores > 1 ? " (" + info.cores + " cores)" : "") : "");
        add("Memory", info.memory ? memorySize(info.memory) : "");
        add("Graphics", (info.gpus || []).join(", "));
        add("Disk", info.disk ? size(info.disk) + (info.free ? " (" + size(info.free) + " free)" : "") : "");
        add("System", info.os ? info.os + (info.kernel ? ", Linux " + info.kernel : "") : "");
        add("Kirkshell", info.kirkshell || "");
        add("Kirkshell released", info.released ? when(new Date(info.released * 1000)) : "");
        add("Hyprland", info.hyprland || "");
        add("Quickshell", info.quickshell || "");
        add("Icons", IconTheme.used ? "Conflux, by MoshiurRahmanAdib" : "");
        add("Line icons", "Lucide (lucide.dev)");
        return r;
    }

    // kirkus: its version, and a way to its updates
    AboutCard {}

    Card {
        SettingRow {
            title: "Computer name"
            note: page.error !== "" ? page.error : "What other computers and devices on your network see. Changing it asks for an administrator's password."
            noteColor: page.error !== "" ? Theme.negative : Theme.textMuted

            KTextField {
                id: nameField
                implicitWidth: 220
                text: page.shownName
                onAccepted: saveName.clicked()
            }
            KButton {
                id: saveName
                text: "Save"
                visible: nameField.text.trim() !== page.shownName
                enabled: nameField.text.trim() !== "" && !page.busy
                onClicked: {
                    if (!enabled) return;
                    page.error = "";
                    page.busy = true;
                    namer.command = ["hostnamectl", "hostname", nameField.text.trim()];
                    namer.running = true;
                }
            }
        }
    }

    Card {
        Repeater {
            model: page.rows

            ValueRow {
                required property var modelData
                title: modelData.label
                value: modelData.value
            }
        }
    }

    KButton {
        text: copied.running ? "Copied" : "Copy Details"
        icon: "copy"
        onClicked: {
            const lines = ["Computer name: " + page.shownName].concat(page.rows.map(r => r.label + ": " + r.value));
            Quickshell.execDetached(["wl-copy", "--", lines.join("\n")]);
            copied.restart();
        }

        Timer {
            id: copied
            interval: 2000
        }
    }

    Process {
        id: reader
        environment: ({ LC_ALL: "C" })
        command: ["sh", "-c", `
            say() { printf '%s\\t%s\\n' "$1" "$2"; }
            # (hostnamectl knows the computer's maker and model; without
            # systemd's hostnamed, the files it reads)
            say name "$(hostnamectl hostname 2>/dev/null || cat /etc/hostname 2>/dev/null)"
            say pretty "$(hostnamectl --pretty hostname 2>/dev/null)"
            say vendor "$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null)"
            say model "$(cat /sys/class/dmi/id/product_name 2>/dev/null)"
            if [ -r /etc/os-release ]; then say os "$(. /etc/os-release; echo "\${PRETTY_NAME:-$NAME}")"; fi
            say kernel "$(uname -r)"
            say cpu "$(sed -n 's/^model name[[:space:]]*: //p' /proc/cpuinfo | head -n 1)"
            # (cores, not threads: nproc counts those)
            say cores "$(awk -F': ' '/^physical id/ { p = $2 } /^core id/ && !seen[p, $2]++ { n++ } END { print n + 0 }' /proc/cpuinfo)"
            # The memory modules, as the computer says they are; else what
            # Linux has of it
            say memory "$(udevadm info --query=property --path=/sys/devices/virtual/dmi/id 2>/dev/null | awk -F= '/^MEMORY_DEVICE_[0-9]+_SIZE=/ { n += $2 } END { if (n > 0) printf "%.0f", n }')"
            say usable "$(awk '/^MemTotal:/ { printf "%.0f", $2 * 1024 }' /proc/meminfo)"
            say disk "$(df -B1 --output=size / 2>/dev/null | tail -n 1 | tr -d ' ')"
            say free "$(df -B1 --output=avail / 2>/dev/null | tail -n 1 | tr -d ' ')"
            # Kirkshell's version, and when it was released (in seconds)
            say kirkshell "$(git -C "$1" log -1 --format=%h 2>/dev/null)"
            say released "$(git -C "$1" log -1 --format=%ct 2>/dev/null)"
            # kirkus: its own Kirkshell has no git folder, but a note of the Kirkshell it's made from (kirkshell/update.sh)
            if [ ! -d "$1/.git" ] && [ -r "$1/version" ]; then
                say kirkshell "$(sed -n 's/^commit=//p' "$1/version" | cut -c1-7), with kirki's changes"
                say released "$(sed -n 's/^time=//p' "$1/version")"
            fi
            say hyprland "$(pacman -Q hyprland 2>/dev/null | cut -d' ' -f2)"
            say quickshell "$(pacman -Q quickshell 2>/dev/null | cut -d' ' -f2)"
            # graphics: the names of the cards' PCI ids
            for d in /sys/class/drm/card*; do
                case \${d##*/} in *-*) continue ;; esac
                [ -r "$d/device/vendor" ] || continue
                v=$(cat "$d/device/vendor"); dev=$(cat "$d/device/device")
                awk -v v="\${v#0x}" -v d="\${dev#0x}" '
                    /^[0-9a-f][0-9a-f][0-9a-f][0-9a-f] / { here = ($1 == v); if (here) vendor = substr($0, 7); next }
                    here && /^\\t[0-9a-f][0-9a-f][0-9a-f][0-9a-f] / && $1 == d { sub(/^\\t[0-9a-f]+ +/, ""); print "gpu\\t" vendor " " $0; exit }
                ' /usr/share/hwdata/pci.ids 2>/dev/null
            done
        `, "sh", Quickshell.shellDir + "/.."]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = { gpus: [] };
                for (const line of text.split("\n")) {
                    const i = line.indexOf("\t");
                    if (i <= 0) continue;
                    const key = line.slice(0, i), value = line.slice(i + 1).trim();
                    if (key === "gpu") {
                        // ("Intel Corporation HD Graphics 6000": the maker's name shortened)
                        const g = value.replace(/ Corporation| Inc\.|, Inc\.| \[AMD\/ATI\]/g, "");
                        if (v.gpus.indexOf(g) < 0) v.gpus.push(g);
                    } else if (["memory", "usable", "disk", "free", "cores", "released"].indexOf(key) >= 0) {
                        v[key] = parseInt(value) || 0;
                    } else {
                        v[key] = value;
                    }
                }
                // (the maker's own name for some models, such as "To Be Filled By O.E.M.", says nothing)
                if (/^(to be filled|system manufacturer|default string|o\.e\.m)/i.test(v.vendor || "")) v.vendor = "";
                if (/^(to be filled|system product name|default string)/i.test(v.model || "")) v.model = "";
                // ("Apple Inc.", "Intel(R) Core(TM) i5-5250U CPU @ 1.60GHz")
                v.vendor = (v.vendor || "").replace(/,?\s*(Inc|Corp|Corporation|(Co\.?,?\s*)?Ltd)\.?$/i, "");
                v.cpu = (v.cpu || "").replace(/\((R|TM)\)/gi, "").replace(/ CPU\b/, "").replace(/\s+/g, " ");
                v.memory = v.memory || v.usable;
                page.info = v;
                nameField.text = v.pretty ? v.pretty : v.name || "";
            }
        }
    }

    Process {
        id: namer
        stderr: StdioCollector { id: namerErr }
        onExited: code => {
            page.busy = false;
            const text = namerErr.text.trim();
            if (code !== 0 && !/access denied|not authorized|cancel/i.test(text))
                page.error = text.replace(/^Could not set /, "Could not change ").split("\n")[0] || "Could not change the computer's name.";
            reader.running = true;
        }
    }
}
