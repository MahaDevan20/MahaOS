import QtQuick
import Quickshell
import Quickshell.Hyprland
import "Theme.js" as Theme

// Workspace pills 1..10 driven by Hyprland's IPC (Quickshell.Hyprland).
// A workspace that exists but is not focused is shown outlined; clicking a pill
// dispatches `workspace N` through hyprctl.
Row {
    id: root

    spacing: 4

    Cmd { id: dispatch }

    function focusedId() {
        return Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : -1
    }

    function exists(id) {
        var list = Hyprland.workspaces.values
        for (var i = 0; i < list.length; i++)
            if (list[i].id === id)
                return true
        return false
    }

    Repeater {
        model: 10

        delegate: Rectangle {
            id: pill
            required property int index
            property int tag: index === 9 ? 10 : index + 1
            property bool focused: root.focusedId() === tag

            width: 20
            height: 20
            radius: 5
            color: focused ? Theme.accent
                 : (root.exists(tag) ? Theme.bgAlt : "transparent")
            border.width: 1
            border.color: root.exists(tag) ? Theme.accentDark : Theme.bgAlt

            Text {
                anchors.centerIn: parent
                text: pill.tag
                color: pill.focused ? Theme.bg : (root.exists(pill.tag) ? Theme.fg : Theme.dim)
                font.family: Theme.monoFont
                font.pixelSize: 10
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: dispatch.run(["hyprctl", "dispatch", "workspace", String(pill.tag)])
            }
        }
    }
}
