// MahaDevan's OS — SDDM greeter theme.
//
// The layout is our own; the input widgets (TextBox, PasswordBox, ComboBox,
// LayoutBox, Background) come from SddmComponents 2.0, the same components the
// stock themes use, so the keyboard layout, session list and password handling
// are SDDM's own code and not a reimplementation. The structure follows
// /usr/share/sddm/themes/elarun (MIT).
//
// theme.conf sets the background to the shipped wallpaper; config.background is
// resolved by SDDM, which is why the path is absolute.

import QtQuick 2.15
import SddmComponents 2.0

Rectangle {
    id: root

    width: 1920
    height: 1080
    color: "#101820"

    LayoutMirroring.enabled: Qt.locale().textDirection == Qt.RightToLeft
    LayoutMirroring.childrenInherit: true

    property int sessionIndex: session.index
    property string clock: ""

    TextConstants { id: textConstants }

    Background {
        anchors.fill: parent
        source: config.background
        fillMode: Image.PreserveAspectCrop
        onStatusChanged: {
            if (status === Image.Error && source !== config.defaultBackground)
                source = config.defaultBackground
        }
    }

    // Dark wash so the wallpaper never fights the text.
    Rectangle {
        anchors.fill: parent
        color: "#b3101820"
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            pw_entry.text = ""
            pw_entry.forceActiveFocus()
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 18

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.clock
            color: "#e6edf3"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 46
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "MahaDevan's OS"
            color: "#23ebd1"
            font.family: "Noto Sans"
            font.pixelSize: 18
        }

        Rectangle {
            width: 400
            height: 250
            radius: 10
            color: "#ee101820"
            border.width: 1
            border.color: "#1b6b7a"

            Column {
                anchors.centerIn: parent
                spacing: 12

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: sddm.hostName
                    color: "#8fa3b3"
                    font.family: "Noto Sans"
                    font.pixelSize: 13
                }

                TextBox {
                    id: user_entry
                    width: 320
                    height: 38
                    text: userModel.lastUser
                    font.pixelSize: 14
                    KeyNavigation.tab: pw_entry
                }

                PasswordBox {
                    id: pw_entry
                    width: 320
                    height: 38
                    font.pixelSize: 14
                    KeyNavigation.tab: login_button
                    Keys.onPressed: {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            sddm.login(user_entry.text, pw_entry.text, root.sessionIndex)
                            event.accepted = true
                        }
                    }
                }

                Rectangle {
                    id: login_button
                    width: 320
                    height: 40
                    radius: 8
                    color: login_area.containsMouse ? "#2ef2da" : "#23ebd1"
                    Text {
                        anchors.centerIn: parent
                        text: "Sign in"
                        color: "#101820"
                        font.family: "Noto Sans"
                        font.pixelSize: 15
                        font.bold: true
                    }
                    MouseArea {
                        id: login_area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sddm.login(user_entry.text, pw_entry.text, root.sessionIndex)
                    }
                    KeyNavigation.tab: session
                }
            }
        }
    }

    // Session and keyboard layout, bottom left; power actions bottom right.
    Row {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 24
        spacing: 10

        ComboBox {
            id: session
            width: 260
            height: 32
            arrowIcon: "angle-down.png"
            model: sessionModel
            index: sessionModel.lastIndex
            font.pixelSize: 13
        }

        LayoutBox {
            id: layoutBox
            width: 120
            height: 32
            arrowIcon: "angle-down.png"
            font.pixelSize: 13
            KeyNavigation.backtab: session
            KeyNavigation.tab: user_entry
        }
    }

    Row {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 24
        spacing: 8

        Repeater {
            model: [
                { "label": "Suspend", "enabled": sddm.canSuspend,  "action": "suspend" },
                { "label": "Restart", "enabled": sddm.canReboot,   "action": "reboot" },
                { "label": "Shut down", "enabled": sddm.canPowerOff, "action": "powerOff" }
            ]

            delegate: Rectangle {
                required property var modelData
                width: 96
                height: 32
                radius: 6
                visible: modelData.enabled
                color: power_area.containsMouse ? "#22303f" : "#cc182430"
                border.width: 1
                border.color: "#1b6b7a"

                Text {
                    anchors.centerIn: parent
                    text: modelData.label
                    color: "#e6edf3"
                    font.family: "Noto Sans"
                    font.pixelSize: 12
                }

                MouseArea {
                    id: power_area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (modelData.action === "suspend") sddm.suspend()
                        else if (modelData.action === "reboot") sddm.reboot()
                        else sddm.powerOff()
                    }
                }
            }
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.clock = Qt.formatDateTime(new Date(), "HH:mm")
    }

    Component.onCompleted: {
        if (user_entry.text === "")
            user_entry.forceActiveFocus()
        else
            pw_entry.forceActiveFocus()
    }
}
