import QtQuick
import Quickshell
import "Theme.js" as Theme

// Clock driven by Quickshell's SystemClock, which fires exactly on the minute
// (no polling loop). Left click opens the notification centre.
//
// The root is an Item, not a Row: a MouseArea with `anchors.fill` cannot be a
// child of a Row (QML warns and the Row stops laying out), so the click target
// sits beside the Row instead of inside it.
Item {
    id: clock

    property var shell
    property int seconds: 0

    implicitWidth: row.implicitWidth
    implicitHeight: 22

    SystemClock {
        id: sysclock
        precision: SystemClock.Minutes
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8

        Text {
            text: Qt.formatDateTime(sysclock.date, "ddd d MMM  HH:mm")
            color: Theme.fg
            font.family: Theme.monoFont
            font.pixelSize: 12
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: if (clock.shell) clock.shell.toggle("center")
    }
}
