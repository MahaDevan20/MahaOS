import QtQuick
import Quickshell
import "Theme.js" as Theme

// Clock driven by Quickshell's SystemClock, which fires exactly on the minute
// (no polling loop). Left click opens the notification centre.
Row {
    id: clock

    property var shell
    property int seconds: 0

    spacing: 8

    SystemClock {
        id: sysclock
        precision: SystemClock.Minutes
    }

    Text {
        text: Qt.formatDateTime(sysclock.date, "ddd d MMM  HH:mm")
        color: Theme.fg
        font.family: Theme.monoFont
        font.pixelSize: 12
        anchors.verticalCenter: parent.verticalCenter
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: if (clock.shell) clock.shell.toggle("center")
    }
}
