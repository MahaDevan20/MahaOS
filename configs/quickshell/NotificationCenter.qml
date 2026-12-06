import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "Theme.js" as Theme

// Notification centre: everything the server still tracks, click the clock in
// the bar to open it. Cleared with the button at the bottom.
PanelWindow {
    id: win

    property var shell
    property var server

    visible: shell.centerOpen
    anchors { top: true; right: true }
    margins { top: Theme.barHeight + 4; right: 8 }
    implicitWidth: 380
    implicitHeight: Math.min(520, list.height + 90)
    color: "transparent"
    focusable: true
    exclusionMode: ExclusionMode.Ignore

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: Theme.bg
        border.width: 1
        border.color: Theme.accentDark

        Column {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            Row {
                width: parent.width
                Text {
                    text: "Notifications"
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: 14
                    font.bold: true
                }
                Item { width: parent.width - 140; height: 1 }
                BarButton {
                    icon: "edit-clear-all"
                    label: "Clear"
                    onClicked: {
                        var items = win.server.trackedNotifications.values.slice()
                        for (var i = 0; i < items.length; i++)
                            items[i].tracked = false
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.bgAlt }

            ListView {
                id: list
                width: parent.width
                height: Math.min(400, contentHeight)
                clip: true
                model: win.server ? win.server.trackedNotifications.values : []
                spacing: 6
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    width: list.width
                    height: text.implicitHeight + 30
                    radius: 6
                    color: hover.containsMouse ? Theme.bgHover : Theme.bgAlt

                    Column {
                        id: text
                        anchors { left: parent.left; right: parent.right; top: parent.top }
                        anchors.margins: 8
                        spacing: 2
                        Text {
                            width: parent.width
                            text: (row.modelData.appName || "Notification") + " · " + (row.modelData.summary || "")
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            visible: (row.modelData.body || "").length > 0
                            text: row.modelData.body || ""
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 10
                            wrapMode: Text.WordWrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: row.modelData.tracked = false
                    }
                }
            }

            Text {
                visible: win.server && win.server.trackedNotifications.values.length === 0
                text: "No notifications"
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 12
            }
        }
    }
}
