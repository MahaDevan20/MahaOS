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
//
// The glyphs come from the shipped Nerd Font, not from an icon theme: themed
// names resolved to nothing on the live ISO (see Theme.js).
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
    property int batteryPercent: haveBattery
        ? Math.round(battery.percentage > 1 ? battery.percentage : battery.percentage * 100)
        : 0

    spacing: 2

    BarButton {
        glyph: status.wifiConnected ? Theme.glyphWifi : (status.wifiOn ? Theme.glyphWifi : Theme.glyphWifiOff)
        glyphColor: status.wifiConnected ? Theme.accent : Theme.dim
        tooltip: "Network"
        onClicked: status.shell.toggle("settings")
    }

    BarButton {
        glyph: Theme.glyphBt
        glyphColor: status.btOn ? Theme.accent : Theme.dim
        visible: Bluetooth.defaultAdapter !== null
        tooltip: "Bluetooth"
        onClicked: status.shell.toggle("settings")
    }

    BarButton {
        glyph: (status.sink && status.sink.audio && status.sink.audio.muted)
            ? Theme.glyphMuted : Theme.glyphVolume
        glyphColor: (status.sink && status.sink.audio && !status.sink.audio.muted)
            ? Theme.fg : Theme.dim
        tooltip: "Volume"
        onClicked: status.shell.toggle("settings")
    }

    BarButton {
        visible: status.haveBattery
        glyph: status.batteryPercent > 25 ? Theme.glyphBattery : Theme.glyphBatteryL
        glyphColor: status.batteryPercent > 20 ? Theme.fg : Theme.danger
        label: status.haveBattery ? status.batteryPercent + "%" : ""
        tooltip: "Battery"
        onClicked: status.shell.toggle("settings")
    }

    BarButton {
        glyph: Theme.glyphPower
        glyphColor: Theme.dim
        tooltip: "Power"
        onClicked: status.shell.toggle("settings")
    }
}
