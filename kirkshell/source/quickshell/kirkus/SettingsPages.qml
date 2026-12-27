import QtQuick
import "pages.js" as KirkusPages

// kirki's own pages in Kirkshell Settings, after Kirkshell's in its StackLayout (SettingsWindow has this there):
// one for each in pages.js's `stack`, in that order.
Repeater {
    id: root

    // The window's DropDownLayer, for the choice boxes
    property Item popupLayer: null

    readonly property var files: ({
        "updates": "UpdatesPage.qml", "versions": "VersionsPage.qml", "history": "HistoryPage.qml",
        "snapshots": "SnapshotsPage.qml", "firewall": "FirewallPage.qml"
    })

    model: KirkusPages.stack

    Loader {
        required property string modelData
        source: root.files[modelData]
        onLoaded: item.popupLayer = Qt.binding(() => root.popupLayer)
    }
}
