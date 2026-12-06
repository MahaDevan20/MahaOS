import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "Theme.js" as Theme

// Clipboard history from cliphist (wl-clipboard's store). Rows show the stored
// text; clicking one puts it back on the clipboard through `cliphist decode | wl-copy`.
PanelWindow {
    id: win

    property var shell
    property var lines: []

    visible: shell.clipboardOpen
    anchors { top: true; left: true; bottom: true; right: true }
    color: "transparent"
    focusable: true
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "mahashell-clipboard"

    onVisibleChanged: if (visible) refresh()

    function refresh() {
        list.read(["sh", "-c", "cliphist list | head -40"])
    }

    Cmd {
        id: list
        onOutput: (text) => {
            var out = []
            var rows = text.split("\n")
            for (var i = 0; i < rows.length; i++) {
                var line = rows[i]
                if (line.length === 0)
                    continue
                var tab = line.indexOf("\t")
                var id = tab > 0 ? line.substring(0, tab) : ""
                var body = tab > 0 ? line.substring(tab + 1) : line
                if (id.length === 0)
                    continue
                out.push({ "id": id, "text": body })
            }
            win.lines = out
        }
    }

    Cmd { id: copy }

    MouseArea {
        anchors.fill: parent
        onClicked: win.shell.closeAll()
    }

    Rectangle {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(60, win.height * 0.15)
        width: Math.min(720, win.width - 80)
        height: Math.min(480, win.height - 160)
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
                text: "Clipboard history"
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: 14
                font.bold: true
            }

            Rectangle { width: parent.width; height: 1; color: Theme.bgAlt }

            ListView {
                id: view
                width: parent.width
                height: parent.height - 60
                clip: true
                model: win.lines
                spacing: 4
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    width: view.width
                    height: 34
                    radius: 6
                    color: hover.containsMouse ? Theme.bgHover : "transparent"

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        width: parent.width - 16
                        text: (row.modelData.text || "").replace(/\s+/g, " ")
                        color: Theme.fg
                        font.family: Theme.monoFont
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            copy.run(["sh", "-c", "cliphist decode " + row.modelData.id + " | wl-copy"])
                            win.shell.closeAll()
                        }
                    }
                }
            }

            Text {
                visible: win.lines.length === 0
                text: "The clipboard history is empty."
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 12
            }
        }
    }
}
