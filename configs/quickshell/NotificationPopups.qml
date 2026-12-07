import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "Theme.js" as Theme

// Notification popups, top right under the bar. The NotificationServer itself
// lives in shell.qml; this window only renders what it tracks.
PanelWindow {
    id: win

    property var shell
    property var server

    visible: server && server.trackedNotifications.values.length > 0 && !shell.centerOpen
    anchors { top: true; right: true }
    margins { top: Theme.barHeight + 8; right: 8 }
    implicitWidth: 360
    implicitHeight: column.height
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    Column {
        id: column
        width: parent.width
        spacing: 8

        Repeater {
            model: win.server ? win.server.trackedNotifications.values.slice(0, 3) : []

            delegate: Rectangle {
                id: card
                required property var modelData
                width: column.width
                height: body.implicitHeight + 24
                radius: Theme.radius
                color: Theme.bg
                border.width: 1
                border.color: modelData.urgency === 2 ? Theme.danger : Theme.accentDark

                Column {
                    id: body
                    anchors { left: parent.left; right: parent.right; top: parent.top }
                    anchors.margins: 12
                    spacing: 3

                    Row {
                        spacing: 8
                        IconImage {
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: 16
                            source: Quickshell.iconPath(card.modelData.appIcon || "dialog-information", true)
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: card.modelData.appName || "Notification"
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 10
                        }
                    }

                    Text {
                        width: parent.width
                        text: card.modelData.summary || ""
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: 13
                        font.bold: true
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        width: parent.width
                        visible: (card.modelData.body || "").length > 0
                        text: card.modelData.body || ""
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 11
                        wrapMode: Text.WordWrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                    }
                }

                // Popups expire on their own. Without this a notification stayed
                // on screen until it was clicked (the M4 ISO kept showing one long
                // after it arrived); urgency 2 (critical) stays until dismissed.
                Timer {
                    interval: 8000
                    running: card.modelData.urgency !== 2
                    onTriggered: card.modelData.tracked = false
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.modelData.tracked = false
                }
            }
        }
    }
}
