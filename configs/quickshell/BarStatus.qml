import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import "Theme.js" as Theme

// Right-hand status cluster. Every value comes from a live service
// (NetworkManager through Quickshell.Networking, PipeWire, UPower, BlueZ) and
// clicking it opens Quick Settings, which is where the controls live.
Row {
    id: status

    property var shell
    property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) || null
    property bool wifiOn: Networking.wifiEnabled
    property bool wifiConnected: wifi !== null && wifi.connected
    property bool btOn: Bluetooth.defaultAdapter ? Bluetooth.defaultAdapter.enabled : false
    property var sink: Pipewire.defaultAudioSink
    property var battery: UPower.displayDevice
    property bool haveBattery: battery && battery.isLaptopBattery && battery.isPresent

    spacing: 2

    BarButton {
        icon: status.wifiConnected ? "network-wireless"
            : (status.wifiOn ? "network-wireless-offline" : "network-wireless-disabled")
        tooltip: "Network"
        onClicked: status.shell.toggle("settings")
    }

    BarButton {
        icon: status.btOn ? "bluetooth-active" : "bluetooth-disabled"
        visible: Bluetooth.defaultAdapter !== null
        onClicked: status.shell.toggle("settings")
    }

    BarButton {
        icon: (status.sink && status.sink.audio && status.sink.audio.muted) ? "audio-volume-muted"
            : (status.sink && status.sink.audio && status.sink.audio.volume > 0.5 ? "audio-volume-high"
            : "audio-volume-medium")
        onClicked: status.shell.toggle("settings")
    }

    Row {
        visible: status.haveBattery
        spacing: 4
        anchors.verticalCenter: parent.verticalCenter

        IconImage {
            anchors.verticalCenter: parent.verticalCenter
            implicitSize: 16
            source: {
                var p = status.haveBattery ? status.battery.percentage : 100
                return Quickshell.iconPath(p > 80 ? "battery-full" : (p > 20 ? "battery-good" : "battery-caution"), true)
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: status.haveBattery
            text: status.haveBattery ? Math.round(status.battery.percentage > 1 ? status.battery.percentage : status.battery.percentage * 100) + "%" : ""
            color: Theme.fg
            font.family: Theme.monoFont
            font.pixelSize: 11
        }
    }

    BarButton {
        icon: "system-shutdown"
        onClicked: status.shell.toggle("settings")
    }
}
