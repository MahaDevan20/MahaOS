import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import "Theme.js" as Theme

// Quick settings: the same state the bar shows, with the controls attached.
// Wi-Fi and Bluetooth act on NetworkManager/BlueZ through Quickshell's services,
// volume acts on the default PipeWire sink, brightness on brightnessctl.
PanelWindow {
    id: win

    property var shell
    property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) || null
    property var sink: Pipewire.defaultAudioSink
    property int brightness: 0
    property int brightnessMax: 0

    visible: shell.settingsOpen
    anchors { top: true; right: true }
    margins { top: Theme.barHeight + 4; right: 8 }
    implicitWidth: Theme.panelWidth
    implicitHeight: content.height + 28
    color: "transparent"
    focusable: true
    exclusionMode: ExclusionMode.Ignore

    Cmd {
        id: brightGet
        onOutput: (text) => {
            var parts = text.trim().split(",")
            if (parts.length >= 2) {
                win.brightness = parseInt(parts[0])
                win.brightnessMax = parseInt(parts[1])
            }
        }
    }
    Cmd { id: action }

    Timer {
        interval: 4000
        running: win.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: brightGet.read(["sh", "-c", "brightnessctl get 2>/dev/null; echo ,; brightnessctl max 2>/dev/null"])
    }

    function setBrightness(v) {
        action.run(["brightnessctl", "set", Math.round(v * 100) + "%"])
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: Theme.bg
        border.width: 1
        border.color: Theme.accentDark

        Column {
            id: content
            anchors { left: parent.left; right: parent.right; top: parent.top }
            anchors.margins: 14
            spacing: 8

            // ---- Wi-Fi -------------------------------------------------------
            Row {
                width: parent.width
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    text: Networking.wifiEnabled ? Theme.glyphWifi : Theme.glyphWifiOff
                    color: Networking.wifiEnabled ? Theme.accent : Theme.dim
                    font.family: Theme.monoFont
                    font.pixelSize: 15
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 90
                    text: Networking.wifiEnabled
                          ? (win.wifi && win.wifi.connected ? "Wi-Fi: " + win.wifi.networks.values.filter(n => n.connected).map(n => n.name).join(", ") : "Wi-Fi: not connected")
                          : "Wi-Fi: off"
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
                BarButton {
                    glyph: Networking.wifiEnabled ? Theme.glyphWifi : Theme.glyphWifiOff
                    label: Networking.wifiEnabled ? "On" : "Off"
                    active: Networking.wifiEnabled
                    onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
                }
            }

            // Networks, strongest first. Only while Wi-Fi is on.
            Column {
                width: parent.width
                spacing: 2
                visible: Networking.wifiEnabled && win.wifi !== null
                Repeater {
                    model: win.wifi ? win.wifi.networks.values
                                    .filter(n => n.name && n.name.length > 0)
                                    .sort((a, b) => b.signalStrength - a.signalStrength)
                                    .slice(0, 6) : []
                    delegate: Rectangle {
                        id: net
                        required property var modelData
                        width: parent.width
                        height: 26
                        radius: 5
                        color: hover.containsMouse ? Theme.bgHover : "transparent"
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 26
                            anchors.verticalCenter: parent.verticalCenter
                            text: net.modelData.name
                            color: net.modelData.connected ? Theme.accent : Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            width: parent.width - 90
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            text: net.modelData.connected ? "connected" : Math.round(net.modelData.signalStrength * 100) + "%"
                            color: Theme.dim
                            font.family: Theme.monoFont
                            font.pixelSize: 10
                        }
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            text: Theme.glyphWifi
                            color: net.modelData.connected ? Theme.accent : Theme.dim
                            font.family: Theme.monoFont
                            font.pixelSize: 12
                        }
                        MouseArea {
                            id: hover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: net.modelData.connected ? net.modelData.disconnect() : net.modelData.connect()
                        }
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.bgAlt }

            // ---- Bluetooth ---------------------------------------------------
            Row {
                width: parent.width
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    text: Theme.glyphBt
                    color: (Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled) ? Theme.accent : Theme.dim
                    font.family: Theme.monoFont
                    font.pixelSize: 15
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 90
                    text: !Bluetooth.defaultAdapter ? "Bluetooth: no adapter"
                          : (Bluetooth.defaultAdapter.enabled
                             ? "Bluetooth: on (" + Bluetooth.devices.values.filter(d => d.connected).length + " connected)"
                             : "Bluetooth: off")
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
                BarButton {
                    visible: Bluetooth.defaultAdapter !== null
                    label: Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled ? "On" : "Off"
                    active: Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled
                    onClicked: if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.bgAlt }

            // ---- Volume ------------------------------------------------------
            Row {
                width: parent.width
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    text: (win.sink && win.sink.audio && win.sink.audio.muted) ? Theme.glyphMuted : Theme.glyphVolume
                    color: Theme.fg
                    font.family: Theme.monoFont
                    font.pixelSize: 15
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.sink && win.sink.audio ? Math.round(win.sink.audio.volume * 100) + "%" : "no sink"
                    color: Theme.fg
                    font.family: Theme.monoFont
                    font.pixelSize: 11
                    width: 44
                }
                Slider {
                    width: parent.width - 110
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: win.sink !== null && win.sink.audio !== null
                    value: win.sink && win.sink.audio ? win.sink.audio.volume : 0
                    onMoved: (v) => {
                        if (win.sink && win.sink.audio) {
                            win.sink.audio.muted = false
                            win.sink.audio.volume = v
                        }
                    }
                }
                BarButton {
                    glyph: win.sink && win.sink.audio && win.sink.audio.muted ? Theme.glyphMuted : Theme.glyphVolume
                    active: win.sink && win.sink.audio && win.sink.audio.muted
                    onClicked: if (win.sink && win.sink.audio) win.sink.audio.muted = !win.sink.audio.muted
                }
            }

            // ---- Brightness --------------------------------------------------
            Row {
                width: parent.width
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    text: Theme.glyphBright
                    color: Theme.fg
                    font.family: Theme.monoFont
                    font.pixelSize: 15
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 44
                    text: win.brightnessMax > 0 ? Math.round(100 * win.brightness / win.brightnessMax) + "%" : "n/a"
                    color: Theme.fg
                    font.family: Theme.monoFont
                    font.pixelSize: 11
                }
                Slider {
                    width: parent.width - 80
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: win.brightnessMax > 0
                    value: win.brightnessMax > 0 ? win.brightness / win.brightnessMax : 0
                    onMoved: (v) => win.setBrightness(v)
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.bgAlt }

            // ---- Session -----------------------------------------------------
            Row {
                width: parent.width
                spacing: 6
                BarButton { glyph: Theme.glyphLock;   label: "Lock";   onClicked: action.run(["sh", "-c", "pidof hyprlock >/dev/null || hyprlock"]) }
                BarButton { glyph: Theme.glyphLogout; label: "Logout"; onClicked: action.run(["hyprctl", "dispatch", "exit"]) }
                BarButton { glyph: Theme.glyphReboot; label: "Reboot"; onClicked: action.run(["systemctl", "reboot"]) }
                BarButton { glyph: Theme.glyphPower;  label: "Off";    onClicked: action.run(["systemctl", "poweroff"]) }
            }

            // ---- Capture -----------------------------------------------------
            Row {
                width: parent.width
                spacing: 6
                BarButton {
                    glyph: Theme.glyphCamera
                    label: "Screenshot"
                    onClicked: {
                        action.run(["sh", "-c", "grim -g \"$(slurp)\" - | wl-copy"])
                        win.shell.closeAll()
                    }
                }
                BarButton {
                    glyph: Theme.glyphRecord
                    glyphColor: Theme.danger
                    label: "Record"
                    onClicked: {
                        action.run(["sh", "-c", "mkdir -p \"$HOME/Videos\"; " +
                            "if pgrep -x wf-recorder >/dev/null; then pkill -INT -x wf-recorder; else " +
                            "nohup wf-recorder -f \"$HOME/Videos/mahaos-$(date +%Y%m%d-%H%M%S).mp4\" >/dev/null 2>&1 & fi"])
                        win.shell.closeAll()
                    }
                }
                BarButton {
                    glyph: Theme.glyphVideo
                    label: "Videos"
                    onClicked: { action.run(["dolphin", Quickshell.env("HOME") + "/Videos"]); win.shell.closeAll() }
                }
            }
        }
    }
}
