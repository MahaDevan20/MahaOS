import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "Theme.js" as Theme

// Application launcher: type to filter every installed .desktop entry, Up/Down
// to choose, Enter to run. Esc or a click outside closes it.
PanelWindow {
    id: win

    property var shell
    property string query: ""
    property var results: []
    property int selected: 0

    visible: shell.launcherOpen
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    focusable: true
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "mahashell-launcher"

    function refresh() {
        var all = DesktopEntries.applications.values
        var q = query.toLowerCase()
        var out = []
        for (var i = 0; i < all.length; i++) {
            var e = all[i]
            if (e.noDisplay)
                continue
            var hay = ((e.name || "") + " " + (e.genericName || "") + " "
                       + (e.keywords || "") + " " + (e.comment || "")).toLowerCase()
            if (q === "" || hay.indexOf(q) >= 0)
                out.push(e)
        }
        results = out.slice(0, 50)
        selected = 0
        list.currentIndex = 0
    }

    function launch(entry) {
        if (!entry)
            return
        var exec = (entry.execString || "").replace(/%[fFuUdDnNickvm]/g, "").trim()
        var args = entry.runInTerminal ? ["kitty", "sh", "-c", exec] : ["sh", "-c", exec]
        Quickshell.execDetached(args)
        shell.closeAll()
    }

    onVisibleChanged: {
        if (visible) {
            query = ""
            refresh()
            input.forceActiveFocus()
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: win.shell.closeAll()
    }

    Rectangle {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(60, win.height * 0.18)
        width: Math.min(640, win.width - 80)
        height: Math.min(460, win.height - 160)
        radius: Theme.radius
        color: Theme.bg
        border.width: 1
        border.color: Theme.accentDark

        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            TextInput {
                id: input
                width: parent.width
                height: 34
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: 18
                selectionColor: Theme.accentDark
                selectedTextColor: Theme.fg
                focus: true
                clip: true
                onTextChanged: { win.query = text; win.refresh() }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: input.text.length === 0
                    text: "Search applications…"
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 18
                }

                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Escape) {
                        win.shell.closeAll()
                        event.accepted = true
                    } else if (event.key === Qt.Key_Down) {
                        win.selected = Math.min(win.selected + 1, win.results.length - 1)
                        list.currentIndex = win.selected
                        event.accepted = true
                    } else if (event.key === Qt.Key_Up) {
                        win.selected = Math.max(win.selected - 1, 0)
                        list.currentIndex = win.selected
                        event.accepted = true
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        win.launch(win.results[win.selected])
                        event.accepted = true
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.bgAlt
            }

            ListView {
                id: list
                width: parent.width
                height: parent.height - 70
                clip: true
                model: win.results
                currentIndex: 0
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: row
                    required property int index
                    required property var modelData
                    width: list.width
                    height: 40
                    radius: 6
                    color: index === win.selected ? Theme.bgHover : "transparent"

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        spacing: 10

                        IconImage {
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: 22
                            source: Quickshell.iconPath(row.modelData.icon, true)
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            Text {
                                text: row.modelData.name || row.modelData.id
                                color: Theme.fg
                                font.family: Theme.font
                                font.pixelSize: 13
                            }
                            Text {
                                visible: (row.modelData.comment || "").length > 0
                                text: row.modelData.comment || ""
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 10
                                elide: Text.ElideRight
                                width: 460
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: win.selected = row.index
                        onClicked: win.launch(row.modelData)
                    }
                }
            }

            Text {
                visible: win.results.length === 0
                text: "Nothing matches “" + win.query + "”"
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 13
            }
        }
    }
}
