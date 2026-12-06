import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

// MahaShell — the MahaDevan's OS desktop shell (Quickshell 0.3).
//
//   quickshell -p /usr/share/mahadevanos/quickshell/shell.qml
//
// Every popup is a layer-shell window owned by this Scope; the bar binds to the
// same flags, so the keybindings in hyprland.lua talk to one IPC target:
//
//   qs -p /usr/share/mahadevanos/quickshell/shell.qml ipc call mahashell launcher
Scope {
    id: shell

    property bool launcherOpen: false
    property bool settingsOpen: false
    property bool clipboardOpen: false
    property bool wallpaperOpen: false
    property bool centerOpen: false

    function setOnly(name) {
        launcherOpen  = name === "launcher"
        settingsOpen  = name === "settings"
        clipboardOpen = name === "clipboard"
        wallpaperOpen = name === "wallpaper"
        centerOpen    = name === "center"
    }

    function isOpen(name) {
        if (name === "launcher")  return launcherOpen
        if (name === "settings")  return settingsOpen
        if (name === "clipboard") return clipboardOpen
        if (name === "wallpaper") return wallpaperOpen
        if (name === "center")    return centerOpen
        return false
    }

    function toggle(name) {
        setOnly(isOpen(name) ? "" : name)
    }

    function closeAll() {
        setOnly("")
    }

    // The notification daemon. Any application that speaks
    // org.freedesktop.Notifications lands here; notifications are tracked so the
    // centre can list them after the popup is gone.
    NotificationServer {
        id: notificationServer
        keepOnReload: true
        bodySupported: true
        imageSupported: true
        actionsSupported: true
        onNotification: (n) => { n.tracked = true }
    }

    Variants {
        model: Quickshell.screens
        delegate: Bar {
            required property var modelData
            shell: shell
            screen: modelData
        }
    }

    Launcher        { shell: shell }
    QuickSettings   { shell: shell }
    ClipboardPanel  { shell: shell }
    WallpaperPanel  { shell: shell }
    NotificationPopups { shell: shell; server: notificationServer }
    NotificationCenter { shell: shell; server: notificationServer }

    // No return-type annotations: `function f(): void` is rejected by the Qt 6.12
    // QML tooling this repository lints with, and IpcHandler only needs a callable.
    IpcHandler {
        target: "mahashell"

        function launcher()  { shell.toggle("launcher") }
        function settings()  { shell.toggle("settings") }
        function clipboard() { shell.toggle("clipboard") }
        function wallpaper() { shell.toggle("wallpaper") }
        function center()    { shell.toggle("center") }
        function close()     { shell.closeAll() }
    }
}
