# M6 real-hardware checklist

Everything M4 could not prove inside a QEMU guest, plus the M6 items that need
the developer's AMD laptop (Ryzen 5 5600H / RX 6500M). Each row records what was
verified in the VM, what is still open, and how to check it on real hardware.

Status vocabulary is the project's own: `TESTED` (evidence exists under
`tests/evidence/`), `IMPLEMENTED (untested)`, `EXPERIMENTAL`, `PLANNED`.

## Controls that need real hardware

These controls are wired to real system services and are `IMPLEMENTED
(untested)` as a group: a VM exposes no battery, no Bluetooth radio, no backlight
and a virtual audio sink, so the code cannot be exercised end to end.

| Control | Backing service | What the VM proved | What is still open | How to check on hardware |
|---|---|---|---|---|
| Battery / power profile (quick settings) | UPower (`Quickshell.UPower`) | The panel hides the battery block when no battery is reported, which is what the VM shows | Percentage, charging state and the "no battery" hide rule on a real pack | Open quick settings on battery and on AC; the percentage must follow `upower -i $(upower -e \| grep BAT)` |
| Brightness slider | `brightnessctl` (backlight class) | The slider hides its percentage when there is no backlight; keybinds call the same binary | Keys and slider actually moving the panel brightness | `brightnessctl max`, then drag the slider and press the brightness keys; the screen must dim |
| Volume slider and mute | PipeWire default sink | Reads and writes the default sink through the shell's slider and `pactl` | Real codec/speaker, HDMI sink switching, mute LED behaviour | Play audio, drag the slider, press the volume keys, check `wpctl status` follows |
| Bluetooth toggle and device list | BlueZ (`Quickshell.Bluetooth`) | The toggle reflects "no adapter" without crashing | Pairing a device, the toggle actually powering the radio | `bluetoothctl` pair a mouse/headset, confirm the toggle state matches `bluetoothctl show` |
| Wi-Fi toggle and network list | NetworkManager (`Quickshell.Networking`) | Mouse-free toggling via IPC; no radio in the default VM NIC setup | Scanning and joining a WPA2 network from the quick-settings list | Join the home AP, then toggle Wi-Fi off/on and confirm `nmcli` agrees |

## Shell features the VM could not reach

| Feature | Why the VM could not prove it | How to check |
|---|---|---|
| Tray menus (`BarTray.qml` → `QsMenuAnchor`) | Nothing on the live session publishes a `StatusNotifierItem`; there is no pointer inside the guest (`usb-tablet` only, QMP `input-send-event` aborts QEMU) | Start any SNI app (e.g. `nm-applet`, `blueman-applet`, Steam), click the icon, confirm the DBusMenu opens next to the icon and its items act |
| Nerd Font glyphs in the panel and terminal | Rendered in the VM screenshots, but only for the bundled `ttf-jetbrains-mono-nerd` face | After a full update check the panel icons and `kitty` still draw glyphs, not boxes |
| Multi-monitor / scale changes | VM has one `virtio-vga` output | Hotplug a second screen, confirm the bar is on every output and `SUPER + P` modes still apply |
| Suspend / resume | QEMU suspend behaves differently from S3 on a laptop | `systemctl suspend`, resume, confirm SDDM/hyprlock asks for the password and the panel clock is right |
| GPU acceleration | `virtio-vga` (virgl not enabled for the test runs) | `vulkaninfo --summary`, `glxinfo -B`, and a Hyprland session with `WLR_RENDERER=vulkan` |
| Laptop function keys (brightness, volume, media) | VM has no ACPI hotkeys for these | Press each: the same actions the keybinds run must fire |

## M6 release steps that are not VM work

- Clean build from scratch on the release host, all tests rerun (M1–M4).
- ISO signed with GPG plus checksums published next to it.
- Boot the written USB stick on the laptop: live boot, Wi-Fi, audio, brightness,
  suspend/resume, then install to a disk **chosen by the human**, never by the
  agent.
- Record the results in `documentation/known-issues.md` and in the M6 row of
  `README.md`; a control is only `TESTED` once a screenshot or log path exists
  under `tests/evidence/`.
