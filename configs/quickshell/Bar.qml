import QtQuick
import Quickshell
import Quickshell.Wayland
import "Theme.js" as Theme

// Top panel, one window per monitor. It reserves its height with exclusiveZone
// so tiled windows start below it.
PanelWindow {
    id: bar

    property var shell

    anchors { top: true; left: true; right: true }
    implicitHeight: Theme.barHeight
    exclusiveZone: Theme.barHeight
    color: Theme.bg
    WlrLayershell.namespace: "mahashell-bar"
    WlrLayershell.layer: WlrLayer.Top

    // Thin accent line at the bottom edge, so the panel reads as part of the
    // theme rather than a plain black strip.
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 1
        color: Theme.accentDark
    }

    Row {
        id: leftCluster
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        BarButton {
            glyph: Theme.glyphLogo
            glyphColor: Theme.accent
            label: "MahaOS"
            active: bar.shell.launcherOpen
            onClicked: bar.shell.toggle("launcher")
        }

        BarWorkspaces { }
    }

    BarClock {
        anchors.centerIn: parent
        shell: bar.shell
    }

    Row {
        id: rightCluster
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        BarTray { barWindow: bar }
        BarStatus { shell: bar.shell }
    }
}
