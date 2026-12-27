.pragma library

// Reading what the printing system (CUPS) says, for services/Printers.qml.
// What it reads comes from the script there, one line per thing:
//   installed / running            the printing system is there, and on
//   default<TAB>NAME               the default printer (empty: none)
//   dest<TAB>NAME<TAB>TYPE<TAB>DEVICE-URI
//                                  a printer (lpstat -l -e): TYPE is
//                                  permanent, temporary or network (found
//                                  on the network, not added)
//   opts<TAB>NAME<TAB>OPTIONS      its details (lpoptions -p NAME)
//   job<TAB>LINE                   a print job (lpstat -o)

// lpoptions' line: key=value pairs; values with spaces are in quotes, and
// a backslash keeps the character after it
function parseOptions(line) {
    const out = {};
    const n = line.length;
    let i = 0;
    while (i < n) {
        while (i < n && line[i] === " ") i++;
        let key = "";
        while (i < n && line[i] !== "=" && line[i] !== " ") key += line[i++];
        if (key === "") {
            i++;
            continue;
        }
        let value = "";
        if (line[i] === "=") {
            i++;
            let quote = "";
            while (i < n) {
                const c = line[i];
                if (c === "\\" && i + 1 < n) {
                    value += line[i + 1];
                    i += 2;
                } else if (quote !== "") {
                    if (c === quote) quote = "";
                    else value += c;
                    i++;
                } else if (c === " ") {
                    break;
                } else if (c === "'" || c === "\"") {
                    quote = c;
                    i++;
                } else {
                    value += c;
                    i++;
                }
            }
        }
        out[key] = value;
    }
    return out;
}

// What printer-state-reasons say, in words (the ones people need to know)
const reasonWords = [
    [/^media-empty|^media-needed/, "Out of paper"],
    [/^media-jam/, "Paper jam"],
    [/^(toner|marker-supply)-empty/, "Out of ink or toner"],
    [/^(toner|marker-supply)-low/, "Low on ink or toner"],
    [/^(door|cover|interlock)-open/, "A cover is open"],
    [/^offline/, "Not connected"],
    [/^paused/, "Paused"],
    [/^(connecting-to-device)/, "Connecting…"]
];

function reasonsText(reasons) {
    const said = [];
    for (const r of String(reasons || "").split(",")) {
        for (const [re, words] of reasonWords) {
            if (re.test(r.trim()) && said.indexOf(words) < 0) said.push(words);
        }
    }
    return said.join(", ");
}

// A printer's name to show: its description, else its name without "_"
function shownName(name, info) {
    return info && info.trim() !== "" ? info.trim() : name.replace(/_/g, " ");
}

function parse(text) {
    const result = { installed: false, running: false, defaultName: "", printers: [], jobs: [] };
    const byName = {};
    for (const line of String(text).split("\n")) {
        const f = line.split("\t");
        if (f[0] === "installed") result.installed = true;
        else if (f[0] === "running") result.running = true;
        else if (f[0] === "default") result.defaultName = f[1] || "";
        else if (f[0] === "dest" && f[1]) {
            const p = {
                name: f[1],
                network: f[2] === "network",
                temporary: f[2] === "temporary",
                uri: f[3] || "",
                text: f[1].replace(/_/g, " "),
                location: "",
                model: "",
                state: 0,
                accepting: true,
                status: ""
            };
            byName[p.name] = p;
            result.printers.push(p);
        } else if (f[0] === "opts" && byName[f[1]]) {
            const p = byName[f[1]];
            const o = parseOptions(f.slice(2).join("\t"));
            p.text = shownName(p.name, o["printer-info"]);
            p.location = o["printer-location"] || "";
            p.model = o["printer-make-and-model"] || "";
            if (!p.uri && o["device-uri"]) p.uri = o["device-uri"];
            p.state = parseInt(o["printer-state"] || "0") || 0;
            p.accepting = o["printer-is-accepting-jobs"] !== "false";
            const why = reasonsText(o["printer-state-reasons"]);
            if (p.network) p.status = "Found on the network";
            else if (p.state === 5) p.status = why !== "" ? "Stopped: " + why : "Stopped";
            else if (p.state === 4) p.status = why !== "" ? "Printing (" + why + ")" : "Printing";
            else if (!p.accepting) p.status = "Not taking print jobs";
            else p.status = why !== "" ? why : "Ready";
        } else if (f[0] === "job" && f[1]) {
            // "Office_Laser-12  tester  1024  Wed Dec 23 00:42:31 2026"
            const m = /^(\S+)-(\d+)\s+(\S+)\s+(\d+)\s+(.*)$/.exec(f.slice(1).join("\t").trim());
            if (m) result.jobs.push({ id: m[1] + "-" + m[2], printer: m[1], number: parseInt(m[2]), owner: m[3], size: parseInt(m[4]), when: m[5].trim() });
        }
    }
    for (const j of result.jobs) {
        const p = byName[j.printer];
        j.printerText = p ? p.text : j.printer.replace(/_/g, " ");
    }
    // the default first, then the others by name; ones only found on the
    // network after those added
    result.printers.sort((a, b) => ((b.name === result.defaultName) - (a.name === result.defaultName))
        || (a.network - b.network) || a.text.localeCompare(b.text));
    return result;
}
