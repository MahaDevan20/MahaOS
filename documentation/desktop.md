# Desktop (M4): MahaShell, Hyprland modules, greeter and boot splash

Status: `TESTED` on the 2026-12-08 ISO and on the disk installed from it. The
shell's every panel surface was exercised in a QEMU guest
(`tests/evidence/2026-12-07/m4/`), and the boot chain was photographed end to end
on the installed disk — graphical GRUB menu, Plymouth splash, SDDM greeter — in
`tests/evidence/2026-12-08/installed-boot-final/`; the Calamares GUI install and
its slideshow are in `tests/evidence/2026-12-08/gui-final/`. The offline checks
(`tests/desktop/check-shell.sh`, 62 checks) also pass. Still `IMPLEMENTED
(untested)`: the tray menus, which need a StatusNotifierItem to exist at all, and
the battery/brightness/volume/Bluetooth/Wi-Fi controls, which need hardware a VM
does not have — the list is in
[`real-hardware-checklist.md`](real-hardware-checklist.md). The beginner-facing
version ships as `/usr/share/doc/mahadevanos/desktop.md` (`mhelp desktop`).

## What starts, and from where

| Piece | Package | Files |
|---|---|---|
| Hyprland entry point | `mahadevanos-settings` | `/etc/xdg/hypr/hyprland.lua` (loads `modules/`) |
| Hyprland modules | `mahadevanos-settings` | `/etc/xdg/hypr/modules/{10-monitors,20-environment,30-look,40-input,50-binds,60-autostart,70-rules}.lua` |
| MahaShell (Quickshell) | `mahadevanos-settings` | `/usr/share/mahadevanos/quickshell/*.qml` |
| Lock screen | `mahadevanos-settings` | `/etc/xdg/hypr/hyprlock.conf` |
| Repair script | `mahadevanos-settings` | `/usr/bin/mahadevanos-reset-hyprland` |
| Greeter theme | `mahadevanos-branding` | `/usr/share/sddm/themes/mahadevanos/` |
| Boot splash | `mahadevanos-branding` | `/usr/share/plymouth/themes/mahadevanos/` |

`60-autostart.lua` starts `qs -p /usr/share/mahadevanos/quickshell/shell.qml`,
the polkit agents and `swaybg` with the wallpaper the user picked (or the shipped
one). NetworkManager and BlueZ applets are no longer started: Quick Settings
drives both through Quickshell's services.

## The shell

`configs/quickshell/` is the source; `configs/quickshell/README.md` lists each
file and `configs/quickshell/UPSTREAM.md` records the pinned Quickshell version,
its licence and why no third-party shell config was forked.

State lives in one `Scope` (`shell.qml`): five booleans (`launcherOpen`,
`settingsOpen`, `clipboardOpen`, `wallpaperOpen`, `centerOpen`) and one
`NotificationServer`. The bar binds to the same flags, so a keybind and a click
open the same popup. IPC:

```bash
qs ipc call mahashell launcher|settings|clipboard|wallpaper|center|close
```

Every popup is a layer-shell `PanelWindow`; the full-screen ones use
`WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive` so the launcher and
the clipboard list can take the keyboard, and `ExclusionMode.Ignore` so they do
not resize the tiled windows behind them.

**Acceptance rule from the blueprint:** every panel control acts on real system
state or is removed. Wi-Fi and Bluetooth read and write `Quickshell.Networking`
(NetworkManager) and `Quickshell.Bluetooth` (BlueZ); volume reads and writes the
default PipeWire sink; battery comes from UPower; the session buttons run
`hyprlock`, `hyprctl dispatch exit` and `systemctl`; screenshots and recordings
are `grim`/`slurp` and `wf-recorder`; the clipboard is `cliphist`, fed by the
`wl-paste --watch` pair that `60-autostart.lua` starts. The brightness slider is
the only polled value (`brightnessctl`), because PipeWire-style signals do not
exist for backlights; it hides its percentage when the machine has no backlight.

Icons in the panel are drawn as Nerd Font glyphs from `Theme.js`, not from an
icon theme: on the first boot of the M4 ISO `Quickshell.iconPath(name, true)`
returned an empty string for every themed name, so the status cluster was blank.
The glyphs only need the `ttf-jetbrains-mono-nerd` package the ISO ships.

## Safe fallback

Three independent escapes from a broken desktop config:

1. **Per-module isolation.** `hyprland.lua` loads each module with `pcall`; a
   module that fails is printed to the compositor log and the rest still load.
2. **Hyprland's own fallback.** If the entry file itself is rejected, Hyprland
   starts on its built-in defaults — the session still comes up, and the keybinds
   fail harmlessly because `qs ipc` cannot reach a shell that is not running.
3. **Repair.** `SUPER + SHIFT + ALT + R` opens `mahadevanos-reset-hyprland`,
   which moves `~/.config/hypr` aside (never deletes it) and copies the shipped
   files back. `Ctrl + Alt + F2` is always a plain TTY: SDDM runs on tty1.

`SUPER + SHIFT + R` remains the ordinary reload after editing a config file.

## Greeter and splash

The SDDM theme (`configs/sddm/theme/`) is our own `Main.qml` on top of SDDM's
`SddmComponents 2.0` widgets (the same widgets the stock themes use, so user
list, session list, keyboard layout and password handling stay SDDM's code). The
background is the shipped wallpaper, dimmed; the card holds user, password and
Sign in; suspend/restart/power-off sit bottom right, session and layout bottom
left.

The Plymouth theme is the shipped `mahadevanos` script theme, selected by
`installer/postinstall/10-mkinitcpio.sh` (`plymouth-set-default-theme`) before
`mkinitcpio -P`, with the `plymouth` hook after `udev` and `splash` on the
kernel command line (`grubcfg.conf` for the installed system,
`configs/grub/grub-defaults` for the fallback file). The live ISO keeps the
plain kernel messages.

## Tests

```bash
tests/desktop/check-shell.sh     # offline: QML parses, modules, binds, packages, theme
scripts/gen-shortcuts.sh --check # the shortcut sheet matches the config
```

What the offline test cannot prove is how the panel looks. That needs the built
ISO in QEMU: the live session screenshot and `hyprctl clients` output are the
evidence (`scripts/test-install-gui.sh` already captures the live session, and
`tests/evidence/<date>/` holds the run).
