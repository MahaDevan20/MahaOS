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
    // Not `shell`: Bar and every popup declare `property var shell`, and an id
    // with the same name is shadowed inside those delegates — `shell: shell`
    // then assigns the property to itself, which is how the bar ended up with
    // `undefined` and every panel click went nowhere (found by booting M4).
    id: root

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
            shell: root
            screen: modelData
        }
    }

    Launcher        { shell: root }
    QuickSettings   { shell: root }
    ClipboardPanel  { shell: root }
    WallpaperPanel  { shell: root }
    NotificationPopups { shell: root; server: notificationServer }
    NotificationCenter { shell: root; server: notificationServer }

    // No return-type annotations: `function f(): void` is rejected by the Qt 6.12
    // QML tooling this repository lints with, and IpcHandler only needs a callable.
    IpcHandler {
        target: "mahashell"

        function launcher()  { root.toggle("launcher") }
        function settings()  { root.toggle("settings") }
        function clipboard() { root.toggle("clipboard") }
        function wallpaper() { root.toggle("wallpaper") }
        function center()    { root.toggle("center") }
        function close()     { root.closeAll() }
    }
}
