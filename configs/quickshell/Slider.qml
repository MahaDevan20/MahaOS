import QtQuick
import "Theme.js" as Theme

// Minimal slider: value is 0..1, `moved(v)` fires while dragging.
Item {
    id: s

    property real value: 0.5
    property bool enabled: true

    signal moved(real v)

    implicitHeight: 26
    implicitWidth: 200
    opacity: enabled ? 1.0 : 0.4

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 6
        radius: 3
        color: Theme.bgAlt

        Rectangle {
            width: track.width * Math.max(0, Math.min(1, s.value))
            height: track.height
            radius: 3
            color: s.enabled ? Theme.accent : Theme.dim
        }
    }

    Rectangle {
        width: 14
        height: 14
        radius: 7
        color: Theme.fg
        anchors.verticalCenter: parent.verticalCenter
        x: Math.max(0, Math.min(s.width - width, s.width * Math.max(0, Math.min(1, s.value)) - width / 2))
    }

    MouseArea {
        anchors.fill: parent
        enabled: s.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: (m) => s.moved(Math.max(0, Math.min(1, m.x / s.width)))
        onPositionChanged: (m) => { if (pressed) s.moved(Math.max(0, Math.min(1, m.x / s.width))) }
    }
}
