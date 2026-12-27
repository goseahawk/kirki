import QtQuick
import "../quickshell/services/printers.js" as Printers

// Checks for how Settings > Printers reads the printing system
// (quickshell/services/printers.js). From the repository folder:
//   QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qml tests/printers-test.qml
QtObject {
    id: test

    property int checks: 0
    property int failures: 0

    function check(ok, what) {
        checks++;
        if (!ok) {
            failures++;
            console.warn("FAIL: " + what);
        }
    }
    function same(got, want, what) {
        check(JSON.stringify(got) === JSON.stringify(want), what + ": got " + JSON.stringify(got) + ", wanted " + JSON.stringify(want));
    }

    Component.onCompleted: {
        // ---- lpoptions' line
        let o = Printers.parseOptions("copies=1 device-uri=socket://127.0.0.1:9100 printer-info='Office Laser' printer-location='Upstairs office' printer-state=3 printer-state-reasons=none");
        same(o["printer-info"], "Office Laser", "a quoted value with a space");
        same(o["printer-location"], "Upstairs office", "another");
        same(o["device-uri"], "socket://127.0.0.1:9100", "a value with : and /");
        same(o["printer-state"], "3", "a plain value");
        same(o["copies"], "1", "the first one");
        o = Printers.parseOptions("printer-info='Kirk\\'s printer' printer-location=Back\\ room job-sheets=none,none flag x=");
        same(o["printer-info"], "Kirk's printer", "a quote kept by a backslash");
        same(o["printer-location"], "Back room", "a space kept by a backslash");
        same(o["job-sheets"], "none,none", "a list");
        same(o["flag"], "", "a key without a value");
        same(o["x"], "", "an empty value");
        same(Printers.parseOptions(""), {}, "nothing");
        o = Printers.parseOptions("printer-info=\"Double quoted\" printer-location=''");
        same(o["printer-info"], "Double quoted", "double quotes");
        same(o["printer-location"], "", "empty quotes");

        // ---- what reasons say
        same(Printers.reasonsText("none"), "", "no reasons");
        same(Printers.reasonsText("media-empty-error"), "Out of paper", "out of paper");
        same(Printers.reasonsText("toner-low-report,media-jam-warning"), "Low on ink or toner, Paper jam", "two reasons");
        same(Printers.reasonsText("marker-supply-empty-error,toner-empty-warning"), "Out of ink or toner", "said once");
        same(Printers.reasonsText("offline-report"), "Not connected", "offline");
        same(Printers.reasonsText("cups-waiting-for-job-completed,something-new"), "", "the ones not worth saying");

        // ---- everything
        const text = [
            "installed",
            "running",
            "default\tOffice_Laser",
            "dest\tHP_OfficeJet_Pro_9010_ABC123\tnetwork\tdnssd://HP%20OfficeJet%20Pro%209010%20%5BABC123%5D._ipp._tcp.local/?uuid=0a1b",
            "opts\tHP_OfficeJet_Pro_9010_ABC123\tdevice-uri=dnssd://HP%20OfficeJet._ipp._tcp.local/ printer-info='HP OfficeJet Pro 9010 [ABC123]' printer-location=Hallway printer-make-and-model='HP OfficeJet Pro 9010 series' printer-type=16777228",
            "dest\tOffice_Laser\tpermanent\tsocket://127.0.0.1:9100",
            "opts\tOffice_Laser\tcopies=1 device-uri=socket://127.0.0.1:9100 printer-info='Office Laser' printer-is-accepting-jobs=true printer-location='Upstairs office' printer-make-and-model='Generic IPP Everywhere Printer' printer-state=4 printer-state-reasons=none",
            "dest\tBasement_Inkjet\tpermanent\tusb://Canon/MX920",
            "opts\tBasement_Inkjet\tprinter-is-accepting-jobs=true printer-state=5 printer-state-reasons=media-empty-error,paused",
            "dest\tAardvark\ttemporary\tipp://aardvark.local/ipp/print",
            "opts\tAardvark\tprinter-is-accepting-jobs=false printer-state=3 printer-state-reasons=none",
            "job\tOffice_Laser-12          tester            1024   Wed Dec 23 00:42:31 2026",
            "job\tBasement_Inkjet-3        alice            20480   Tue Dec 22 21:05:00 2026",
            "job\tnot a job line",
            ""
        ].join("\n");
        const r = Printers.parse(text);
        check(r.installed && r.running, "installed and running");
        same(r.defaultName, "Office_Laser", "the default");
        same(r.printers.map(p => p.name), ["Office_Laser", "Aardvark", "Basement_Inkjet", "HP_OfficeJet_Pro_9010_ABC123"],
             "the default first, then by name, the ones only found on the network last");
        const laser = r.printers[0];
        same(laser.text, "Office Laser", "a printer's name: its description");
        same(laser.location, "Upstairs office", "where it is");
        same(laser.model, "Generic IPP Everywhere Printer", "its model");
        same(laser.status, "Printing", "printing");
        same(laser.network, false, "an added printer is not just found on the network");
        const ink = r.printers.find(p => p.name === "Basement_Inkjet");
        same(ink.text, "Basement Inkjet", "no description: its name, without _");
        same(ink.state, 5, "stopped");
        same(ink.status, "Stopped: Out of paper, Paused", "stopped, and why");
        same(ink.uri, "usb://Canon/MX920", "its connection");
        same(r.printers.find(p => p.name === "Aardvark").status, "Not taking print jobs", "not taking jobs");
        same(r.printers.find(p => p.name === "Aardvark").temporary, true, "a temporary one");
        const hp = r.printers[3];
        same(hp.network, true, "found on the network");
        same(hp.status, "Found on the network", "says so");
        same(hp.text, "HP OfficeJet Pro 9010 [ABC123]", "its description");
        same(hp.uri.indexOf("dnssd://HP%20OfficeJet%20Pro"), 0, "its address from lpstat, not lpoptions");
        same(r.jobs.length, 2, "two jobs (and a line that isn't one)");
        same(r.jobs[0], { id: "Office_Laser-12", printer: "Office_Laser", number: 12, owner: "tester", size: 1024,
                          when: "Wed Dec 23 00:42:31 2026", printerText: "Office Laser" }, "a job");
        same(r.jobs[1].printerText, "Basement Inkjet", "a job's printer, by its shown name");

        // printer names with - in them
        const r2 = Printers.parse("dest\tHP-Laser-2\tpermanent\tusb://x\njob\tHP-Laser-2-7  bob  1  now");
        same(r2.jobs[0].printer, "HP-Laser-2", "a job on a printer with - in its name");
        same(r2.jobs[0].number, 7, "its number");

        // not installed, or not running
        const r3 = Printers.parse("");
        check(!r3.installed && !r3.running && r3.printers.length === 0, "nothing: not installed");
        const r4 = Printers.parse("installed\ndefault\t\n");
        check(r4.installed && !r4.running && r4.defaultName === "", "installed, not running, no default");

        console.warn(checks + " checks, " + failures + " failed");
        Qt.exit(failures === 0 ? 0 : 1);
    }
}
