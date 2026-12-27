import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import "pages.js" as KirkusPages

// What kirki adds to the shell itself (shell.qml has it). kirk-system-update opens kirki's pages in Kirkshell
// Settings with "qs ipc call kirkus open PAGE": a Kirkshell without them (an account's own copy, or one from before)
// doesn't answer, and it opens System Update's own window instead.
Scope {
    // kirki's pages in Settings' list and its search, and their other names (pages.js). Handed over from here, so
    // that Kirkshell's common folder works without this one too (Kirkshell's tests use it by itself).
    Binding {
        target: Ui
        property: "withKirkus"
        value: ({ pages: KirkusPages.add(Ui.kirkshellPages), names: KirkusPages.addNames(Ui.kirkshellPageNames) })
    }

    IpcHandler {
        target: "kirkus"
        function open(page: string): void { Ui.openSettings(page || "updates"); }
    }
}
