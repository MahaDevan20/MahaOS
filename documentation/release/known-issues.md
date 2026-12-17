# MahaOS 0.1 release candidate — known issues

Status labels: `TESTED` (a log or screenshot exists under `tests/evidence/`),
`IMPLEMENTED (untested)`, `EXPERIMENTAL`, `PLANNED`.

This is the honest list for the M6 release candidate. The long history of
found-and-fixed defects stays in `documentation/known-issues.md`.

## Release and signing

| Issue | Status |
|---|---|
| The ISO is not signed yet. `scripts/sign-release.sh` waits for your GPG key; no private key was created or stored by the build or the agent. See `documentation/release/signing.md`. | `IMPLEMENTED (untested)` |
| Only the automated QEMU tests have run on this ISO. The physical-laptop checklist (`documentation/release/usb-and-laptop-test.md`) is not done. | `PLANNED` (human step) |
| The build is repeatable (pinned Arch archive date `2026/11/01`, recorded manifest) but not bit-for-bit reproducible. A rebuild on another day or with a changed host toolchain produces a different SHA-256. | limitation |
| The clean build needs internet on the build host: the pinned Arch archive (`archive.archlinux.org`), official Arch mirrors for the clean chroot, and the Calamares source tarball. On 2026-12-17 Codeberg blocked this build host's IPv6 address (HTTP 429); the verified tarball (SHA-256 `733bbb…`) was fetched over IPv4 and placed in the package directory for the build. | limitation |
| The installed system uses normal Arch mirrors and needs internet for `pacman -Syu`; the installer itself works offline. | by design |
| Local packages are built in a clean chroot whose default repository is today's Arch mirrors. `scripts/build-repo.sh` now injects the pinned archive's `kpmcore 26.08.2-1` for Calamares so its `libkpmcore` soname matches the pinned ISO (`documentation/known-issues.md` #71). | `TESTED` fixed (2026-12-17 clean build) |

## Installer

| Issue | Status |
|---|---|
| **Optional encryption is LUKS1 and EXPERIMENTAL.** "Encrypt system" is off by default. GRUB cannot unlock LUKS2/argon2id, so only LUKS1 is offered. GRUB asks for the passphrase once, the initramfs asks again (Plymouth graphical prompt), and snapshot boot entries unlock the container with `cryptomount -u`. Tested in QEMU: install, both kernels, snapshots and rollback. Lost passphrase means unrecoverable data. | `EXPERIMENTAL` |
| The Calamares GUI install is tested by the automated QEMU test (`scripts/test-install-gui.sh`) on a UEFI qcow2 disk, not on physical hardware. | `TESTED` in QEMU; physical `PLANNED` |
| "Install alongside Windows" with automatic resize is not offered. Dual boot needs manual partitioning and a backup; BitLocker/Windows details are in the USB/laptop guide. | `PLANNED` |
| Legacy BIOS/CSM boot is not supported. UEFI only. | by design (v1) |
| **Secure Boot is not supported.** The ISO and its unsigned modules (including `nvidia-open`) will not boot with Secure Boot on. Turn Secure Boot off before booting; see the laptop guide. | by design (v1) |
| The live session has the documented test password and passwordless sudo. They are removed by the installer; the install fails if they survive. Test harnesses also use fixed test passphrases (`mahaos12`, `tester`/`test`), never production credentials. | by design |
| The installed GRUB 2.16 btrfs reader skips a file's final partial block, so `/boot` files are padded to 4096 bytes by `mahaos-padboot` (install, mkinitcpio post hook, alpm hook). Re-check after any GRUB upgrade (`documentation/known-issues.md` #50/#52). | `TESTED` in QEMU; keep watching |
| Snapshot boot, rollback and post-rollback two-kernel boot are proved only in UEFI QEMU so far. Real-hardware snapshot boot is in the laptop checklist. | `TESTED` in QEMU; hardware `IMPLEMENTED (untested)` |

## Hardware and graphics

| Issue | Status |
|---|---|
| **NVIDIA proprietary driver is not tested on real hardware.** Detection logic and offline package selection are unit-tested (41 cases); the offline `/opt/mahaos-offline` repo holds `nvidia-open`, `nvidia-open-lts`, `nvidia-utils`, `nvidia-prime` and EGL/Wayland packages from the pinned Arch date. **Do not call NVIDIA supported.** Follow the manual NVIDIA test in `documentation/hardware-detection.md`. | `IMPLEMENTED (untested)` |
| Legacy NVIDIA (pre-Turing) GPUs stay on `nouveau`: Arch's legacy branches are AUR-only and are not shipped. The reason is logged in `/var/log/mahaos/hardware.log`. | `IMPLEMENTED (untested)` |
| Hybrid NVIDIA + Intel/AMD iGPU installs `nvidia-prime` (`prime-run`) but writes no Xorg configuration; display-manager routing is untested. | `IMPLEMENTED (untested)` |
| AMD and Intel graphics rely on Mesa and `vulkan-radeon`/`vulkan-intel` from the ISO with no extra packages. The QEMU guest has a virtual GPU; **real AMD (RX 6500M) and Intel hardware are untested** until the laptop checklist passes (`vulkaninfo --summary`, `glxinfo -B`). | `IMPLEMENTED (untested)` |
| VirtualBox (`virtualbox-guest-utils`, `xorg-xrandr`) and VMware (`open-vm-tools` closure) guest tools are selected by unit-tested detection and present in the offline repo, but have not been booted in those hypervisors. | `IMPLEMENTED (untested)` |
| `thermald` is enabled only on Intel bare metal (skipped in VMs and on AMD, with the reason logged). The decision is unit-tested; Intel hardware is untested. | `IMPLEMENTED (untested)` |
| **Hardware-only controls** cannot be proved in the QEMU test VM: Wi-Fi scan/join/toggle, audio output, brightness slider and keys, volume slider/mute/keys, suspend/resume, battery/UPower percentage and charging, Bluetooth pairing/toggle, laptop function keys, multi-monitor and scale changes, real GPU acceleration, tray menus. They are wired to real services (NetworkManager, PipeWire, `brightnessctl`, systemd-logind, UPower, BlueZ, Quickshell) and listed with pass/fail boxes in `documentation/release/usb-and-laptop-test.md`. | `IMPLEMENTED (untested)` |
| zram swap (`zram0`, zstd, priority 100) and `power-profiles-daemon` are enabled and verified in the QEMU guest (`zramctl`, `swapon`, `systemctl is-active power-profiles-daemon`). Real-laptop behaviour (power profiles switching, suspend interaction) is still to check. | `TESTED` in QEMU; real laptop `PLANNED` |
| The first-boot service (`mahaos-first-boot`) runs once, writes `/var/log/mahaos/hardware.log` and is skipped afterwards. Verified in QEMU; check once on the laptop. | `TESTED` in QEMU; hardware `PLANNED` |

## Desktop (Hyprland + MahaShell)

| Issue | Status |
|---|---|
| **Tray menus are EXPERIMENTAL.** `BarTray.qml` renders `SystemTray` items and opens their DBusMenu with `QsMenuAnchor`. No StatusNotifierItem is started by the live ISO and the VM test cannot click them (no pointer in the headless guest), so the menus have never been opened. Test on the laptop with `nm-applet`, `blueman-applet` or `steam`. | `EXPERIMENTAL` |
| Nerd Font glyphs in the panel and Kitty render for the bundled `ttf-jetbrains-mono-nerd` in VM screenshots; re-check after a full system update. | `IMPLEMENTED (untested)` after update |
| Dolphin features (F4 terminal panel, preview pane, archive browsing, network locations, Git plugin) are configured and packaged; only the binary, package and launcher entry are checked. | `IMPLEMENTED (untested)` |
| `btrfs-assistant` availability in the official repos varies; if it disappears from `extra`, the ISO build fails until the package list is fixed or it is built into `repo/`. | maintenance risk |
| GTK apps may look inconsistent under Hyprland until `qt6ct`/`nwg-look` are configured. | cosmetic |
| The Hyprland configuration is seven modules behind one loader with a reset keybind (`SUPER + SHIFT + ALT + R`) and a fallback session; typed shell/panel features are tested in QEMU, look-and-feel on the laptop is not. | `TESTED` in QEMU |
| Multi-monitor, hotplug and scaling are untested (VM has one virtual output). | `IMPLEMENTED (untested)` |

## Profiles and optional software

| Issue | Status |
|---|---|
| `mahaos-setup` profiles (`gaming`, `dev`, `virtualization`, `ai`, `zen-kernel`, `aur-yay-bin`) are unit-tested with fake `pacman`/`snapper`/`sudo`; they have not been run on a real installed system. | `IMPLEMENTED (untested)` |
| `aur-yay-bin` builds `yay-bin` from the AUR as a user build (never root) with an unreviewed warning; AUR packages are third-party and unreviewed. | `EXPERIMENTAL` |
| AI profile installs `ollama` and `python-pip` only; model weights are never bundled and are a large manual download with a disk-space warning. | by design |
| Gaming/AI/dev profiles pull large package sets; run them only with free disk space and a snapshot. | by design |

## Security notes

- The installer sets up the firewall (`ufw`) active with deny incoming and
  nothing allowed by default. Remote services are not enabled by default.
- No AUR builds run as root; the ISO carries prebuilt local packages only.
- Release signing and public distribution are not done yet; they wait for your
  key (`documentation/release/signing.md`).
- Public beta items remain `PLANNED`: own signed package repository, Secure
  Boot, install-alongside-Windows auto-resize, custom settings/store/monitor
  apps, AI assistant, website, fingerprint readers.
