# The desktop

MahaDevan's OS starts Hyprland (the window manager) and **MahaShell**, the panel
at the top of the screen. Everything in the panel is a real control for a real
part of the system — nothing is decoration.

## The panel

| Where | What | What it does |
|---|---|---|
| Left | **MahaOS** button | opens the launcher (same as `Super + D`) |
| Left | **1 … 10** | the ten workspaces; the filled one is where you are, click one to switch |
| Middle | **clock** | click it to open the notification centre |
| Right | Wi-Fi, Bluetooth, speaker, battery, power | click any of them to open Quick Settings |

**Quick Settings** (`Super + Shift + E`) is where the controls live:

- **Wi-Fi** on/off, and the strongest networks around — click one to connect,
  click the connected one to disconnect.
- **Bluetooth** on/off, with how many devices are connected.
- **Volume** slider for the current output (the same one the volume keys use).
- **Brightness** slider, on machines that have a backlight.
- **Lock / Logout / Reboot / Off**.
- **Screenshot** (crop with the mouse), **Record** (start/stop a screen
  recording in `~/Videos`), **Videos** (opens the folder).

## The launcher

`Super + D` (or the MahaOS button). Type a few letters of the program's name,
`Up`/`Down` to choose, `Enter` to start it. `Esc` closes it. Every installed
application appears, exactly as in the application menu.

## Notifications

Popups appear in the top right and disappear by themselves. The clock holds the
ones you missed: click an entry to dismiss it, or **Clear** to dismiss all.

## Clipboard history

`Super + V` lists what you copied recently (text and copied files), newest
first. Click an entry to put it back on the clipboard.

## Wallpaper

`Super + Shift + W` shows the wallpapers in `/usr/share/backgrounds/mahadevanos`
and your own pictures in `~/Pictures`. The choice is remembered for the next
login.

## Locking the screen

`Super + Shift + L`, or **Lock** in Quick Settings. Type your password to come
back. Nothing on the lock screen can be reached without it.

## If something looks wrong

The panel is an ordinary program (`quickshell`). If it disappears, the windows
and the keyboard shortcuts keep working; open a terminal with `Super + Q` and
start it again:

```bash
qs -p /usr/share/mahadevanos/quickshell/shell.qml &
```

If the desktop itself comes up wrong after you edited a configuration file, put
the shipped configuration back:

```bash
mahadevanos-reset-hyprland        # or Super + Shift + Alt + R
```

Your old files are moved aside, never deleted. And `Ctrl + Alt + F2` is always a
plain text console if the graphical session is unusable — log in there, fix
things, and `Ctrl + Alt + F1` returns to the desktop.

Every keyboard shortcut is listed in `mhelp keys`.
