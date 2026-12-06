import QtQuick
import Quickshell
import Quickshell.Wayland
import "Theme.js" as Theme

// Wallpaper picker: lists the shipped wallpapers and the user's own pictures,
// sets the chosen one with swaybg (the same tool the session starts with) and
// remembers it in ~/.config/mahadevanos/wallpaper so the next login uses it.
PanelWindow {
    id: win

    property var shell
    property var files: []
    property string current: ""

    visible: shell.wallpaperOpen
    anchors { top: true; left: true; bottom: true; right: true }
    color: "transparent"
    focusable: true
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "mahashell-wallpaper"

    onVisibleChanged: if (visible) refresh()

    function refresh() {
        find.read(["sh", "-c",
            "cat \"$HOME/.config/mahadevanos/wallpaper\" 2>/dev/null; echo '---'; " +
            "ls -1 /usr/share/backgrounds/mahadevanos/*.png /usr/share/backgrounds/mahadevanos/*.jpg 2>/dev/null; " +
            "ls -1 \"$HOME/Pictures/wallpapers\"/*.png \"$HOME/Pictures/wallpapers\"/*.jpg \"$HOME/Pictures\"/*.png \"$HOME/Pictures\"/*.jpg 2>/dev/null"])
    }

    Cmd {
        id: find
        onOutput: (text) => {
            var parts = text.split("\n---\n")
            win.current = (parts[0] || "").trim()
            var out = []
            var rows = (parts[1] || "").split("\n")
            for (var i = 0; i < rows.length; i++)
                if (rows[i].trim().length > 0)
                    out.push(rows[i].trim())
            win.files = out
        }
    }

    Cmd { id: setter }

    function choose(path) {
        setter.run(["sh", "-c",
            "mkdir -p \"$HOME/.config/mahadevanos\"; " +
            "printf '%s\\n' \"" + path + "\" > \"$HOME/.config/mahadevanos/wallpaper\"; " +
            "pkill -x swaybg 2>/dev/null; " +
            "nohup swaybg -i \"" + path + "\" -m fill >/dev/null 2>&1 &"])
        win.current = path
        win.shell.closeAll()
    }

    MouseArea {
        anchors.fill: parent
        onClicked: win.shell.closeAll()
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(900, win.width - 80)
        height: Math.min(560, win.height - 120)
        radius: Theme.radius
        color: Theme.bg
        border.width: 1
        border.color: Theme.accentDark

        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 8

            Text {
                text: "Wallpapers"
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: 14
                font.bold: true
            }

            Rectangle { width: parent.width; height: 1; color: Theme.bgAlt }

            GridView {
                width: parent.width
                height: parent.height - 60
                cellWidth: 200
                cellHeight: 130
                clip: true
                model: win.files

                delegate: Rectangle {
                    id: thumb
                    required property var modelData
                    width: 190
                    height: 120
                    radius: 6
                    color: Theme.bgAlt
                    border.width: thumb.modelData === win.current ? 2 : 1
                    border.color: thumb.modelData === win.current ? Theme.accent : Theme.bgHover

                    Image {
                        anchors.fill: parent
                        anchors.margins: 4
                        source: "file://" + thumb.modelData
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        clip: true
                    }

                    Text {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        anchors.margins: 6
                        text: thumb.modelData.split("/").pop()
                        color: Theme.fg
                        style: Text.Outline
                        styleColor: Theme.bg
                        font.family: Theme.font
                        font.pixelSize: 9
                        elide: Text.ElideMiddle
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.choose(thumb.modelData)
                    }
                }
            }

            Text {
                visible: win.files.length === 0
                text: "No wallpapers found in /usr/share/backgrounds/mahadevanos or ~/Pictures."
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 12
            }
        }
    }
}
