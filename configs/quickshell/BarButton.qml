import QtQuick
import Quickshell
import Quickshell.Widgets
import "Theme.js" as Theme

// A bar button. `glyph` draws a Nerd Font character and is the normal choice
// (see Theme.js for why themed icon names are unreliable here); `icon` still
// takes a themed name for the rare case the theme is known to have it.
Rectangle {
    id: btn

    property string icon: ""
    property string glyph: ""
    property string label: ""
    property bool active: false
    property int iconSize: 15
    property color glyphColor: Theme.fg
    property string tooltip: ""

    signal clicked()

    implicitWidth: Math.max(26, row.implicitWidth + 14)
    implicitHeight: 24
    radius: Theme.radius - 2
    color: (active || hover.containsMouse) ? Theme.bgHover : "transparent"
    border.width: active ? 1 : 0
    border.color: Theme.accentDark

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        Text {
            visible: btn.glyph.length > 0
            text: btn.glyph
            color: btn.active ? Theme.accent : btn.glyphColor
            font.family: Theme.monoFont
            font.pixelSize: btn.iconSize
            anchors.verticalCenter: parent.verticalCenter
        }

        IconImage {
            visible: btn.icon.length > 0 && btn.glyph.length === 0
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
