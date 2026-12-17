# MahaOS 0.1 release candidate — release notes

Date: 2026-12-17 (M6)
ISO: `out/mahaos-2026.12.17-x86_64.iso`
Size: `3321057280` bytes (3.1 GiB)
SHA-256: `23058a2ab290ea4c837bba59d09ade36c6a5a3f23d62e1a2c420139e7e43dea4`

Base: Arch Linux x86_64, packages pinned to the Arch Linux Archive date
`2026/11/01`. Kernel `linux 7.2.11.arch1-1` (default) and `linux-lts
6.18.60-1` (fallback). UEFI only. Secure Boot is not supported yet.

## What MahaOS is

MahaOS is an Arch-based desktop distribution with a Garuda-style **offline
install**: boot the USB, get a ready Hyprland desktop with the MahaShell panel,
start Calamares, answer a few questions, reboot into a finished system on
Btrfs with GRUB, `snapper` snapshots and `grub-btrfs` rollback.

- **No downloads during install.** Calamares `unpackfs` copies the live
  squashfs image to disk. The installed system uses normal Arch mirrors later.
- **Desktop:** Hyprland with a split, reset-safe configuration; MahaShell
  (Quickshell) bar, launcher, notifications, quick settings, clipboard history,
  wallpaper picker and `hyprlock`; Kitty, Dolphin, SDDM theme, Plymouth splash
  and GRUB theme; fallback session and safe-graphics boot entry.
- **Recovery:** `snap-pac` snapshots around every pacman transaction; GRUB
  **Snapshots** submenu boots a snapshot read-only through an overlay; rollback
  and GRUB repair are documented in `documentation/recovery/`.
- **Hardware:** AMD and Intel GPUs need nothing extra (Mesa, Vulkan). The ISO
  carries an offline repository `/opt/mahaos-offline` with QEMU/VirtualBox/VMware
  guest tools and the NVIDIA open driver packages; detection runs at install
  and first boot and logs to `/var/log/mahaos/hardware.log`.
- **Performance defaults:** `zram-generator` swap, `power-profiles-daemon`
  (skipped if `tlp`/`tuned` is installed), `thermald` on Intel bare metal only.
- **Optional profiles:** the `mahaos-setup` tool installs gaming, dev,
  virtualization, AI, zen-kernel and optional AUR helper profiles from normal
  mirrors (not part of the base ISO), with a snapshot first.
- **Learning material offline:** `mhelp`, command/shortcut/network/recovery
  guides, a first-terminal hint and a practice folder in every new account.

## What is tested on this clean build

Evidence directory: `tests/evidence/2026-12-17/m6/`.

| Area | Result | Evidence |
|---|---|---|
| Clean build from scratch by one command (`./scripts/build-release.sh`) | **TESTED** — local packages rebuilt in clean chroot, ISO built, manifest + repo-origin check passed | `m6/build/` |
| Calamares GUI install (UEFI QEMU, OCR + installed-disk audit, restart control) | **TESTED** | `m6/gui/gui-install-audit.txt` |
| Installed system boots both kernels (`linux`, `linux-lts`) | **TESTED** — `VERIFY RESULT: PASSED` on both | `m6/snap/installed-boot-{linux,lts}.txt` |
| M3 snapshots + protected anchor + GRUB submenu + snapshot boot + rollback | **TESTED** — `SNAPSHOTS RESULT: PASSED`, `SNAPSHOT BOOT RESULT: PASSED`, then both kernels boot the rolled-back disk | `m6/snap/snapshots-check.txt`, `snapshot-boot.txt`, `installed-boot-*.txt` |
| Encrypted install chain (LUKS1, EXPERIMENTAL): GUI install, snapshots, snapshot boot + rollback, both kernels | **TESTED in QEMU** (feature stays EXPERIMENTAL) | `m6/enc/` |
| Hardware-detection unit tests | **TESTED** — 41 passed, 0 failed | `m6/unit/hw-detect.log` |
| `mahaos-setup` profile tool unit tests | **TESTED** — 68 passed, 0 failed | `m6/unit/mahaos-setup.log` |
| Shellcheck on all scripts | **TESTED** — exit 0 | `m6/static/shellcheck.log` |
| Secrets check on the repo | **TESTED** — `SECRETS CHECK: PASSED` | `m6/static/secrets.log` |
| Offline desktop / learning checks | **TESTED** — 62 and 114 checks passed | `m6/static/check-shell.log`, `check-learning.log` |
| QEMU guest tools, first-boot service, zram swap, power-profiles-daemon | **TESTED in the QEMU guest** | `m6/snap/installed-boot-*.txt`, `m6/enc/installed-boot-*.txt` |
| Earlier M4 desktop/boot branding (GRUB menu, Plymouth, SDDM, panel controls in QEMU) | **TESTED in QEMU** on the M4 ISO (unchanged area; see `tests/evidence/2026-12-07/` and `2026-12-08/`) | prior evidence |

## What is experimental

- **LUKS1 full-disk encryption** (`EXPERIMENTAL`, off by default in Calamares).
  GRUB cannot unlock LUKS2/argon2id, so only LUKS1 is offered. GRUB asks for the
  passphrase once, the initramfs asks again via Plymouth, and grub-btrfs
  snapshot entries unlock with `cryptomount -u`. It passed the QEMU chain
  above. Losing the passphrase makes the data unrecoverable. Do not use it on
  data you cannot reinstall.
- **Tray menus** (`BarTray.qml` / `QsMenuAnchor`) — no StatusNotifierItem is
  started by the live ISO and the headless VM test cannot click one, so the
  menus have never been opened.
- **`aur-yay-bin` profile** — builds `yay-bin` from the AUR as a user build
  (never root), with an unreviewed-package warning. AUR packages are
  third-party.

## What is untested

Everything that needs physical hardware or was not part of the QEMU tests:

- **Physical laptop test** (AMD Ryzen 5 5600H / RX 6500M): USB boot, Wi-Fi,
  audio, brightness, volume, suspend/resume, battery, Bluetooth, function keys,
  GPU acceleration (`vulkaninfo --summary`, `glxinfo -B`), power profiles,
  zram, multi-monitor, first boot, both kernels, snapshot submenu. Checklist
  and pass/fail boxes: `documentation/release/usb-and-laptop-test.md`.
- **NVIDIA proprietary driver** — `IMPLEMENTED (untested)`. Detection and
  offline package selection are unit-tested; **do not call NVIDIA supported**
  until the manual real-hardware test in `documentation/hardware-detection.md`
  passes. Legacy NVIDIA (pre-Turing) stays on `nouveau` (AUR-only branches are
  not shipped). Hybrid `prime-run` is untested.
- **AMD/Intel GPU acceleration on real hardware** (the VM uses `virtio-vga`).
- **VirtualBox and VMware guest tools** — unit-tested detection and present in
  the offline repo, not booted in those hypervisors.
- **`thermald` on Intel bare metal** — decision unit-tested; QEMU/AMD skiplog
  verified only in VM.
- **Profiles on an installed system** — unit tests with fake commands only;
  none of the profiles has been run against real packages.
- **Dolphin extra features** — terminal panel, preview pane, archive browsing,
  network locations and Git plugin are configured and packaged but not
  exercised.
- **Secure Boot, legacy BIOS, install-alongside-Windows auto-resize** — not
  supported (`PLANNED` / by design for v1).
- **GPG release signing** — `IMPLEMENTED (untested)`: `scripts/sign-release.sh`
  and `documentation/release/signing.md` are ready; the ISO is unsigned until
  you supply your key.

## Known issues and limitations

See [`known-issues.md`](known-issues.md) for the full list, including NVIDIA
status, LUKS1 experimental, tray menus experimental, hardware-only controls,
the GRUB `/boot` padding requirement, Codeberg download limitations, and test
passphrases.

## Build, sign, test

- Clean build from scratch: [`build-instructions.md`](build-instructions.md)
  — one command: `./scripts/build-release.sh`.
- Signing with your own GPG key: [`signing.md`](signing.md).
- USB write and laptop test: [`usb-and-laptop-test.md`](usb-and-laptop-test.md).

## Verify the ISO

```bash
cd out
sha256sum -c mahaos-2026.12.17-x86_64.iso.sha256
```

## Status summary

| Item | Status |
|---|---|
| Offline installer, Btrfs + GRUB + snapshots, Hyprland desktop, learning material, hardware detection, profiles tool, performance defaults | `TESTED` in UEFI QEMU |
| Hardware detection + guest tools + zram/ppd | `TESTED` in QEMU; real hardware `PLANNED` |
| NVIDIA driver path | `IMPLEMENTED (untested)` |
| Optional LUKS1 | `EXPERIMENTAL` (tested in QEMU) |
| Tray menus, `aur-yay-bin` profile | `EXPERIMENTAL` |
| Release signing | `IMPLEMENTED (untested)` (waits for your key) |
| Physical USB / AMD laptop test | `PLANNED` (human step) |
| M7+ (own repo, Secure Boot, settings apps, AI, website, public beta, BIOS, Windows resize) | `PLANNED` (deferred) |
