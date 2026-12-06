# MahaShell — the MahaDevan's OS desktop shell

Quickshell 0.3.2 QML shipped by `mahadevanos-settings` to
`/usr/share/mahadevanos/quickshell/` and started by
`/etc/xdg/hypr/modules/60-autostart.lua`:

```
qs -p /usr/share/mahadevanos/quickshell/shell.qml
```

| File | What it is |
|---|---|
| `shell.qml` | root `Scope`: popup state, the `NotificationServer`, the bar, the IPC target |
| `Bar.qml` | top panel, one window per monitor, reserves its height |
| `BarButton.qml` | icon/label button used everywhere |
| `BarWorkspaces.qml` | workspace pills 1…10 from `Quickshell.Hyprland` |
| `BarClock.qml` | clock from `SystemClock`; click opens the notification centre |
| `BarTray.qml` | `SystemTray` items with their `DBusMenu` |
| `BarStatus.qml` | Wi-Fi, Bluetooth, volume, battery indicators |
| `QuickSettings.qml` | Wi-Fi + networks, Bluetooth, volume, brightness, session, screenshot/record |
| `Launcher.qml` | application launcher (`DesktopEntries`), type to filter |
| `NotificationPopups.qml` | transient notification cards, top right |
| `NotificationCenter.qml` | tracked notifications, clearable |
| `ClipboardPanel.qml` | `cliphist` history, click to copy |
| `WallpaperPanel.qml` | wallpaper picker, remembers the choice |
| `Slider.qml`, `Cmd.qml` | shared slider and process helper |
| `Theme.js` | palette shared with Kitty/Hyprland |

Every control acts on real system state — NetworkManager and BlueZ through
Quickshell's services, the default PipeWire sink for volume, `brightnessctl`
for the backlight, `loginctl`/`systemctl` for the session — and nothing is
displayed that does not come from a live service.

## Talking to the shell

The keybinds in `configs/hypr/modules/50-binds.lua` and the shell share one IPC
target:

```bash
qs ipc call mahashell launcher    # SUPER + D
qs ipc call mahashell clipboard   # SUPER + V
qs ipc call mahashell settings    # SUPER + SHIFT + E
qs ipc call mahashell wallpaper   # SUPER + SHIFT + W
qs ipc call mahashell center      # SUPER + SHIFT + N
qs ipc call mahashell close       # close whatever is open
```

## If the shell misbehaves

The panel is a normal Wayland client: if `quickshell` crashes, the compositor
and every window keep running and the keybinds still work (they call
`qs ipc`, which simply fails). Restart it from a terminal:

```bash
pkill -x quickshell; qs -p /usr/share/mahadevanos/quickshell/shell.qml &
```

`qs -p … -c` prints QML errors to stderr; that is the first thing to read.

Provenance (toolkit version, licence, why no upstream shell was forked):
[`UPSTREAM.md`](UPSTREAM.md).
