# Desktop (M4) tests

Two layers, because the offline checks cannot see a desktop:

| Test | What it proves | Needs |
|---|---|---|
| `check-shell.sh` | The QML parses, the packages install it, the loader and `modules/` agree, every bind is documented, the greeter theme declares its API, the ISO list carries the shell packages and the Nerd Font, Dolphin is configured for the terminal panel and archives | nothing (no session, no ISO) |
| `qemu-shell.py` | The shell actually runs: panel, launcher, notifications, quick settings, clipboard, wallpapers, capture, lock, crash and the config fallback | a built ISO, `qemu-system-x86_64`, OVMF |

## Driving the live ISO

`qemu-shell.py` keeps one QEMU running (UEFI, 4 GiB, virtio-vga, no window,
serial + monitor sockets, `usb-tablet` for a real absolute pointer) and exposes
one subcommand per action, so a step can be inspected without restarting the VM:

```bash
tests/desktop/qemu-shell.py boot            # newest out/mahadevanos-*.iso, log in
tests/desktop/qemu-shell.py cmd "hyprctl layers"   # run something in the session
tests/desktop/qemu-shell.py shot 01-panel   # screendump -> tests/evidence/<date>/m4/
tests/desktop/qemu-shell.py click 1225 63   # pointer + real QEMU button events
tests/desktop/qemu-shell.py type kitty      # QEMU keyboard
tests/desktop/qemu-shell.py key ret
tests/desktop/qemu-shell.py put FILE DEST   # copy a file in (base64 over serial)
tests/desktop/qemu-shell.py stop
```

Notes that cost time to learn:

* `qs ipc call` needs `-p /usr/share/mahadevanos/quickshell/shell.qml`; without it
  the CLI cannot find the instance.
* The bar is a layer-shell surface: `hyprctl layers` lists it as
  `mahashell-bar`, `hyprctl clients` does not.
* Commands sent over the serial console do not inherit `WAYLAND_DISPLAY` or
  `HYPRLAND_INSTANCE_SIGNATURE` — export both, or Hyprland's own tools and the
  shell's IPC fail with "cannot connect".
* `hyprctl dispatch` parses its argument as Lua here, so a dispatcher with
  arguments has to arrive as one quoted string (`hyprctl dispatch 'movecursor 1 2'`).
* `sendkey` reaches whatever window has keyboard focus (that is how the
  launcher was typed into).
* **Pointer clicks do not work in this setup.** The guest only follows the
  `usb-tablet` absolute device, whose events need QMP `input-send-event`; this
  QEMU build refuses that command from HMP and aborts (SIGABRT) when it is
  addressed to the tablet over QMP. HMP's relative `mouse_move` / `mouse_button`
  and the PS/2 mouse produce no movement at all. Anything that can only be
  reached by clicking — the tray menus (`QsMenuAnchor`), the wallpaper
  thumbnails, the Wi-Fi On/Off button — therefore stays untested here and is
  recorded as such in `documentation/known-issues.md`.
