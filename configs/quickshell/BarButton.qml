import QtQuick
import Quickshell
import Quickshell.Widgets
import "Theme.js" as Theme

Rectangle {
    id: btn

    property string icon: ""
    property string label: ""
    property bool active: false
    property int iconSize: 16
    property string tooltip: ""

    signal clicked()

    implicitWidth: Math.max(26, row.implicitWidth + 14)
    implicitHeight: 24
    radius: 6
    color: (active || hover.containsMouse) ? Theme.bgHover : "transparent"

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        IconImage {
            visible: btn.icon.length > 0
            source: btn.icon.length > 0 ? Quickshell.iconPath(btn.icon, true) : ""
            implicitSize: btn.iconSize
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            visible: btn.label.length > 0
            text: btn.label
            color: Theme.fg
            font.family: Theme.monoFont
            font.pixelSize: 12
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }
}
