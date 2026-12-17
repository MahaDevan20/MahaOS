# MahaOS

> Rename note: this project was formerly MahaDevan's OS; it is now MahaOS (slug `mahaos`). Git history is kept.

**Display name:** MahaOS — **technical slug:** `mahaos`
**Base:** Arch Linux, x86_64, UEFI-first — **Build host:** Arch-based (CachyOS/Garuda)

An Arch-based distribution with a Garuda-style offline install: boot the USB, get a
working Hyprland desktop, click **Install MahaOS**, answer a few questions,
reboot into a finished Btrfs + GRUB + snapper system. Nothing is downloaded during
the install.

This repository is driven by [`OS_BLUEPRINT.md`](OS_BLUEPRINT.md). If the blueprint
and this README disagree, the blueprint wins.

---

## Status

Honest labels only: `TESTED`, `IMPLEMENTED (untested)`, `EXPERIMENTAL`, `PLANNED`.

| Milestone | Scope | Status |
|---|---|---|
| M0 | Host check and repository scaffold | `TESTED` for the scaffold; host is missing `archiso`, `devtools`, `shellcheck`, `squashfs-tools` (see `documentation/development/host-check.md`) |
| M1 | Bootable minimal live ISO | `TESTED` — `out/mahaos-2026.11.21-x86_64.iso` boots under UEFI QEMU (OVMF, 4 GiB) to SDDM → Hyprland as `liveuser`, and the **safe graphics** entry boots too; evidence in `tests/evidence/2026-11-21/` |
| M2 | Calamares offline installer + minimal desktop | `TESTED` for live autostart, the offline install pipeline (one 1024 MiB ESP + one Btrfs root, `@`/`@home`/`@log`/`@cache`/`@snapshots`, pre-unpackfs root-mount guard) and the installed-system boot (`scripts/test-boot.sh --disk`, `scripts/test-install-auto.sh`); the hand-clicked Calamares GUI walkthrough is still `IMPLEMENTED (untested)` |
| M3 | Btrfs snapshots and recovery | `TESTED` — snapshots are created, protected and listed in GRUB, and a snapshot booted from the Snapshots submenu verified its read-only overlay and rolled back cleanly; evidence in `tests/evidence/2026-12-07/snapshots-check.txt` and `snapshot-boot.txt` |
| M4 | Desktop experience and branding | `TESTED` on the 2026-12-08 ISO and its installed disk for the panel (bar, launcher, notifications, quick settings, clipboard, wallpaper picker, screenshot/recording, lock/unlock, crash recovery — `tests/evidence/2026-12-07/m4/`), Kitty with the MahaOS theme and the `mhelp` hint, the Calamares GUI install including its slideshow, and the whole boot chain: graphical GRUB menu, Plymouth splash and SDDM greeter (`tests/evidence/2026-12-08/`). `IMPLEMENTED (untested)`: the battery, brightness, volume, Bluetooth and Wi-Fi controls decode real services but a VM has none of that hardware, and tray menus need a StatusNotifierItem — all listed in [the M6 real-hardware checklist](documentation/real-hardware-checklist.md) |
| M4a | Learning material for new users | `TESTED` — three offline guides, `mhelp`, the terminal hint, `/etc/skel/practice` and the cheat-sheet launcher, all shipped by `mahaos-learning` |
| M5 | Hardware detection, profiles, optional LUKS | `TESTED` in QEMU: detection unit tests (41), profiles unit tests (68), first-boot service, QEMU guest tools, zram + power-profiles-daemon, encrypted LUKS1 chain; `IMPLEMENTED (untested)`: NVIDIA driver on real hardware, legacy/hybrid NVIDIA, VirtualBox/VMware guest tools, thermald on Intel; `EXPERIMENTAL`: LUKS1 and the aur-yay-bin profile |
| M6 | Release candidate | Clean build from scratch by one command, all automated tests rerun, shellcheck and secrets check: `TESTED` (evidence `tests/evidence/2026-12-17/m6/`). GPG signing: `IMPLEMENTED (untested)` until you supply a key (`documentation/release/signing.md`). USB boot and AMD laptop hardware test: `PLANNED` (human step, `documentation/release/usb-and-laptop-test.md`) |

The installer is verified by `scripts/test-install-auto.sh --install`, which now
runs the modules of the shipped `settings.conf` exec sequence (including
`displaymanager`, `services-systemd` and `grubcfg`), audits every module config
against the Calamares 3.4.2 schema, and fails on any key Calamares would ignore;
`--boot-installed --kernel both` then boots the installed disk on `linux` **and**
`linux-lts` and requires the login prompt on both. See
`tests/install/README.md` and `documentation/known-issues.md`.

The M6 release-candidate ISO is `out/mahaos-2026.12.17-x86_64.iso` (3.1 GiB, 3321057280
bytes, 743 packages, pinned 2026/11/01, SHA-256
`23058a2ab290ea4c837bba59d09ade36c6a5a3f23d62e1a2c420139e7e43dea4`), built from scratch by
one command (`./scripts/build-release.sh`). It passed the Calamares GUI install, both-kernel
boot, snapshot + rollback, encrypted-install and static checks; evidence is in
`tests/evidence/2026-12-17/m6/`. Release notes, known issues, signing and the USB/laptop test
guide are under [`documentation/release/`](documentation/release/). Earlier evidence
(`tests/evidence/2026-12-07/`, `2026-12-08/`) backs the M4 desktop and boot branding.

---

## Quick start

```bash
# 0. Host tools (Arch-based host). These are the M0 requirements:
sudo pacman -S --needed archiso devtools qemu-full edk2-ovmf git base-devel \
  squashfs-tools libisoburn mtools shellcheck tesseract python3 curl

# 1. Build the whole release (local packages in clean chroot + ISO) in one command:
./scripts/build-release.sh

# 2. Boot it under UEFI QEMU and capture evidence
./scripts/test-boot.sh
```

Release build instructions, signing and the USB/laptop test guide are under
[`documentation/release/`](documentation/release/).

Output lands in `out/`:

```
out/mahaos-<date>-x86_64.iso
out/mahaos-<date>-x86_64.iso.sha256
out/mahaos-<date>-x86_64.iso.manifest.txt
out/build.log
out/test-boot.log
out/test-boot.png
```

Verify a download with `sha256sum -c out/*.sha256`.

---

## Layout

```text
branding/      logos, wallpapers, GRUB theme, Calamares branding, Plymouth
iso/profile/   archiso profile (profiledef.sh, pacman.conf, airootfs/, efiboot/)
iso/packages/  split package lists: base.txt desktop.txt live-only.txt firmware.txt
iso/checks/    repo-origin and manifest checks
installer/     Calamares settings/modules/branding + post-install shellprocess scripts
packaging/     PKGBUILDs: mahaos-branding, -settings, -learning, -bootpad,
               calamares-config
repo/          local pacman repo (binaries gitignored, PKGBUILDs tracked)
configs/       hyprland, kitty, dolphin, sddm, snapper, grub, ufw, quickshell, bootpad
learning/      the offline guides, mhelp, the terminal hint and the practice files
profiles/      post-install profiles: gaming, dev, virtualization, ai
scripts/       build-repo.sh, build-iso.sh, test-boot.sh, test-install.sh, checksum.sh
tests/         automation + evidence/
documentation/ build, install, recovery, architecture, known issues
```

## Learning material and shortcuts

Everything a new user needs to find their way is **offline**, shipped by two
packages built into `repo/` — nothing is copied into the ISO by hand:

| What | Where | Shipped by |
|---|---|---|
| Beginner command guide (navigating, files, finding, permissions, packages, disks, network, snapshots, safety) | `/usr/share/doc/mahaos/commands.md` | `mahaos-learning` |
| Every keyboard shortcut, **generated** from `configs/hypr/hyprland.lua` | `/usr/share/doc/mahaos/shortcuts.md` | `mahaos-learning` |
| Network guide (Ethernet, Wi-Fi applet, `nmcli`, `nmtui`, hidden networks, static IP, troubleshooting) | `/usr/share/doc/mahaos/network.md` | `mahaos-learning` |
| `mhelp` — `mhelp commands`, `mhelp keys`, `mhelp network`, `mhelp <word>` | `/usr/bin/mhelp` | `mahaos-learning` |
| One-line hint the first time a terminal opens ("Type mhelp for commands, shortcuts and network help") | `/etc/profile.d/10-mahaos-hint.sh` | `mahaos-learning` |
| Practice folder with sample files and a README, for every new account | `/etc/skel/practice/` (and `~/practice`) | `mahaos-learning` |
| Cheat-sheet and Help launcher entries (reachable from wofi, `Super + D`) | `/usr/share/applications/mahaos-{shortcuts,help}.desktop` | `mahaos-learning` |
| Man pages (`man ls`, `man pacman`) | — | `man-db`, `man-pages` in `iso/packages/desktop.txt` |
| `/boot` padding after every kernel upgrade and every `mkinitcpio` run | `/usr/bin/mahaos-padboot`, an alpm hook and a mkinitcpio post hook | `mahaos-bootpad` |

`shortcuts.md` is not written by hand. `scripts/gen-shortcuts.sh` reads the
`hl.bind(...)` calls of the compositor config and the descriptions in
`configs/hypr/shortcuts.tsv`, and **fails** if a bind has no description or a
description has no bind — so the sheet cannot drift from what the desktop does.
`scripts/build-repo.sh` regenerates it before packaging and
`tests/docs/check-learning.sh` fails if the committed copy is stale.

See [documentation/learning-files.md](documentation/learning-files.md) for the
details and [documentation/keybindings.md](documentation/keybindings.md) for the
shortcut table.

## Rules that matter

- Installer is **offline** (`unpackfs` of the live squashfs). No `pacstrap`, no downloads.
- Reuse mature components. No homemade kernel, compositor, package manager or installer.
- All scripts are `bash` with `set -euo pipefail`.
- Never touch real disks from automation. Disk tests use `build/test-disk.qcow2`.
- No AUR builds as root; review every PKGBUILD.
- Never claim a boot test passed without a saved log.

## Documentation

- [Build](documentation/development/build.md)
- [Host check](documentation/development/host-check.md)
- [Architecture](documentation/architecture.md)
- [Manual install test](documentation/installation/manual-test.md)
- [Learning files and shortcuts](documentation/learning-files.md)
- [Snapshots and recovery](documentation/recovery/README.md): booting a snapshot,
  rolling back, repairing GRUB from the live USB
- [Known issues](documentation/known-issues.md)
- [M6 real-hardware checklist](documentation/real-hardware-checklist.md): what
  a VM cannot prove (battery, Bluetooth, brightness, volume, tray menus) and how
  to check it on the laptop

## License

MIT — see [LICENSE](LICENSE). Upstream components keep their own licenses.
