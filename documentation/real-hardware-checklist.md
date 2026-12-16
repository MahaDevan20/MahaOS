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

## M5 hardware detection, guest tools and NVIDIA driver

Detection logic is unit-tested with fake `lspci -nn` output
(`tests/hw/test-hw-detect.sh`). The QEMU/KVM guest-tool path is tested in the
VM install/boot runs (log: `tests/evidence/2026-12-15/m5/`). The rows below
cannot be proven in a QEMU guest without passthrough and are
`IMPLEMENTED (untested)`.

| Item | Status | What the VM proved | How to check on real hardware |
|---|---|---|---|
| NVIDIA Turing or newer (`nvidia-open` + `nvidia-open-lts`, initramfs modules, `nvidia-drm.modeset=1`) | IMPLEMENTED (untested) | Detection plan and offline package selection only (unit test) | Follow `documentation/hardware-detection.md` "Manual test on real NVIDIA hardware" steps 1-10; record GPU model, PCI ID, `nvidia-smi`, `cat /sys/module/nvidia_drm/parameters/modeset`, both-kernel boot and snapshot rollback |
| Legacy NVIDIA (pre-Turing): keep `nouveau`, log reason | IMPLEMENTED (untested) | Detection classifies old names as legacy (unit test) | On an old NVIDIA card confirm `/var/log/mahaos/hardware.log` says legacy is AUR-only and `pacman -Q` has no `nvidia-*`; desktop comes up on nouveau |
| Hybrid NVIDIA + Intel/AMD iGPU (`nvidia-prime`, `prime-run`) | IMPLEMENTED (untested) | Detection sets `prime=yes` and selects `nvidia-prime` (unit test) | On a hybrid laptop run `prime-run glxinfo -B`, confirm NVIDIA renderer; check the desktop still runs on the iGPU |
| AMD / Intel GPU needs nothing extra (Mesa, Vulkan) | IMPLEMENTED (untested) | No extra package selected (unit test) | Boot on AMD and Intel machines; `glxinfo -B`/`vulkaninfo --summary` show the GPU and Hyprland starts |
| VirtualBox guest tools (`virtualbox-guest-utils`, `xorg-xrandr`) | IMPLEMENTED (untested) | Detection selects both packages (unit test); packages are in the offline repo | Install in VirtualBox, log shows `hypervisor: virtualbox` and both packages installed, `vboxservice.service` enabled, shared clipboard/resize works |
| VMware guest tools (`open-vm-tools` + dependency closure) | IMPLEMENTED (untested) | Detection selects the closure (unit test); packages are in the offline repo | Install in VMware, log shows `hypervisor: vmware`, `vmtoolsd.service` enabled, clipboard/time sync works |
| thermald on Intel bare metal (skipped in VMs and on AMD) | IMPLEMENTED (untested on hardware) | Decision function unit-tested; QEMU guest log shows `thermald: skip: virtual machine (qemu)` | Boot an Intel laptop; `systemctl is-enabled thermald.service` is `enabled`, `hardware.log` says enabled; on AMD it says skipped |
| zram swap and power-profiles-daemon | TESTED in QEMU guest | zram0 active in `swapon`, ppd enabled and active, log lines present (verify-installed / GUI audit) | On a laptop check `zramctl`, `powerprofilesctl` and the log; with tlp/tuned installed ppd is skipped |
| First-boot service on real hardware | TESTED in QEMU guest; verify once on hardware | Marker `/var/lib/mahaos/first-boot.done` and the `first-boot setup` section exist after the first boot; service skipped on the second boot | After a real install reboot once and check the same files; `systemctl status mahaos-first-boot` shows the condition skipped on the next boot |

## M6 release steps that are not VM work

- Clean build from scratch on the release host, all tests rerun (M1–M4).
- ISO signed with GPG plus checksums published next to it.
- Boot the written USB stick on the laptop: live boot, Wi-Fi, audio, brightness,
  suspend/resume, then install to a disk **chosen by the human**, never by the
  agent.
- Record the results in `documentation/known-issues.md` and in the M6 row of
  `README.md`; a control is only `TESTED` once a screenshot or log path exists
  under `tests/evidence/`.
