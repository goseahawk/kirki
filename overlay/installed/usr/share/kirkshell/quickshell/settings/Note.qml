import QtQuick
import QtQuick.Layouts
import qs.common

// A line of explanation under a setting
KText {
    Layout.fillWidth: true
    color: Theme.textMuted
    font.pointSize: Theme.smallFontSize
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
}
