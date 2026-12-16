# Hardware detection and NVIDIA driver (M5)

Status: hardware detection and guest tools are TESTED in QEMU/KVM.
NVIDIA detection is unit-tested with fake `lspci` output and the driver
install is **IMPLEMENTED (untested)** on real hardware. Do not call NVIDIA
supported until the manual test below passes on a real machine.

## What runs, and when

| Stage | Script | Runs as |
|---|---|---|
| Install (target chroot) | `/usr/share/mahaos/postinstall/50-hardware-detect.sh` | Calamares `shellprocess` |
| First boot | `/usr/bin/mahaos-first-boot` (`mahaos-first-boot.service`) | root, once (`/var/lib/mahaos/first-boot.done`) |

Both source the same pure detection library `/usr/share/mahaos/hw-detect.sh`
and the apply helper `/usr/share/mahaos/hw-apply.sh`. Both stages write to
`/var/log/mahaos/hardware.log`. Detection never fails an install: missing
packages or a failed `mkinitcpio` are logged as warnings.

The detection library is unit-tested with fake `lspci -nn` output:
`tests/hw/test-hw-detect.sh` (41 cases, includes NVIDIA Turing+, legacy and
unknown names, hybrid Intel/AMD + NVIDIA, and QEMU/VirtualBox/VMware/Hyper-V).

## Graphics

| GPU | Action |
|---|---|
| AMD (vendor `1002`) | Nothing extra. Mesa and Vulkan RADV are already installed. |
| Intel (vendor `8086`) | Nothing extra. Mesa and Vulkan ANV are already installed. |
| NVIDIA Turing or newer (`TU`/`GA`/`GH`/`AD`/`GB`, RTX 20/30/40/50, GTX 16, A100/H100/L40) | Install `nvidia-open` (stock `linux` kernel) and `nvidia-open-lts` (fallback `linux-lts` kernel), plus `nvidia-utils` and the EGL/Wayland libraries, all from `/opt/mahaos-offline`. Add `nvidia nvidia_modeset nvidia_uvm nvidia_drm` to `MODULES` in `/etc/mkinitcpio.conf` and rebuild the initramfs for both kernels. `nvidia-drm.modeset=1` is in the GRUB cmdline (`installer/calamares/modules/grubcfg.conf` and `configs/grub/grub-defaults`). |
| NVIDIA Turing or newer on a hybrid laptop (Intel or AMD iGPU + NVIDIA dGPU) | The same driver packages plus `nvidia-prime` (`prime-run` offload). |
| NVIDIA older than Turing (Kepler/Maxwell/Pascal/Volta) or unknown | **No proprietary driver.** Arch's legacy branches (580xx/470xx/390xx) are AUR-only (verified 2026-12-15 against the pinned archive); the ISO never installs AUR packages. `nouveau` stays in use and the reason is written to `/var/log/mahaos/hardware.log`. |

The conflict guard in `hw_install_nvidia` checks the pacman database for any
`nvidia-open`, `nvidia-open-lts`, `nvidia-open-dkms`, `nvidia-utils`,
`nvidia-lts` or `nvidia-dkms` before installing; if a stack is already there
it is left alone. `nvidia-open` and `nvidia-open-lts` own different files
(asserted by `scripts/build-offline-repo.sh`) so both can be installed for the
two kernels without a file conflict.

## Offline repository

`scripts/build-offline-repo.sh` builds `repo/offline/` from the pinned Arch
Archive date (`2026/11/01`, same date and versions as the rest of the ISO). In
the ISO it is copied to `/opt/mahaos-offline/` with a pacman repository
database (`mahaos-offline.db.tar.gz`) and `OFFLINE_MANIFEST.txt` (name,
version, filename, SHA-256). Every file is verified against the archive
database SHA-256 during the build, and `scripts/build-iso.sh` checks the
manifest again before copying.

Guest tools (part 1):

- QEMU/KVM: `qemu-guest-agent`, `spice-vdagent`
- VirtualBox: `virtualbox-guest-utils`, `xorg-xrandr`
- VMware: `open-vm-tools` and its dependencies (`libdnet`, `libmspack`,
  `libsigc++`, `libxss`, `lsb-release`, `uriparser`, `xmlsec`)

The Arch `qemu-guest-agent` unit has `BindTo=dev-virtio\x2dports-org.qemu.guest_agent.0.device`.
In a QEMU VM without the guest-agent channel (the automated test VM does not
attach one) that device never exists, and the pending start job blocked
`multi-user.target` and `graphical.target` until the device timeout. That was
found in M5 part 4 when `power-profiles-daemon` (WantedBy `graphical.target`)
stayed inactive. `mahaos-settings` now ships a full unit override
`/etc/systemd/system/qemu-guest-agent.service` (dependencies cannot be cleared
with a drop-in, see `systemd.unit(5)`) without `BindTo=`/`After=` and with
`ConditionPathExists=/dev/virtio-ports/org.qemu.guest_agent.0`, so the agent
runs only when the port exists and boot never waits on a missing device.

NVIDIA (part 2): `nvidia-open`, `nvidia-open-lts`, `nvidia-utils`,
`nvidia-prime`, `egl-wayland`, `egl-wayland2`, `egl-gbm`, `egl-x11`,
`eglexternalplatform`.

Only the QEMU/KVM guest-tool path is tested here (the automated VM tests run
under QEMU/KVM). VirtualBox and VMware guest tool paths are unit-tested at the
detection level only; they are listed in `documentation/real-hardware-checklist.md`.

## Manual test on real NVIDIA hardware

Do this on a spare machine or a VM with PCI passthrough. Do not test on a
machine whose disk you cannot lose.

1. Boot the MahaOS ISO in UEFI mode. Open a terminal and record the GPU:
   `lspci -nn | grep -Ei 'vga|3d controller'`. Confirm the PCI ID is NVIDIA
   (`10de:`) and the card is Turing or newer (RTX 20/30/40/50, GTX 16,
   or a datacenter card listed above).
2. Run the normal Calamares install (no encryption first). Reboot into the
   installed system; add `nomodeset` only if the live session fails to start.
3. After login, check `/var/log/mahaos/hardware.log`. Expected lines:
   - `GPU vendors: nvidia` (or `intel nvidia` / `amd nvidia` on hybrid)
   - `NVIDIA generation: turing_plus`
   - `ok: installed ... nvidia-open nvidia-open-lts ...`
   - `NVIDIA initramfs modules: MODULES=(btrfs nvidia nvidia_modeset nvidia_uvm nvidia_drm)`
   - `ok: initramfs rebuilt for both kernels`
   - `hybrid graphics: nvidia-prime installed` (hybrid only)
4. Check the packages: `pacman -Q nvidia-open nvidia-open-lts nvidia-utils`
   (and `nvidia-prime` on hybrid). Check the kernel command line:
   `cat /proc/cmdline | grep -o nvidia-drm.modeset=1`.
5. Check the module is loaded and KMS is on:
   `lsmod | grep nvidia_drm`, `cat /sys/module/nvidia_drm/parameters/modeset`
   (must print `Y`), `nvidia-smi` (must list the GPU).
6. Reboot with the fallback kernel: at the GRUB menu pick `MahaOS (linux-lts)`
   (or boot the snapshot). Repeat step 5; `nvidia_drm` must load there too.
7. Hybrid laptops: run `prime-run glxinfo -B` and confirm the renderer is the
   NVIDIA GPU; the desktop should still use the iGPU by default.
8. Snapshots: create a test snapshot (`sudo snapper create -d m5-nvidia-test`),
   make a harmless change, roll back from the GRUB Snapshots submenu, boot, and
   confirm the NVIDIA driver still loads and the system boots both kernels.
9. Power off and reboot normally: `mahaos-first-boot.service` must not rerun
   (`/var/lib/mahaos/first-boot.done` exists and `systemctl status
   mahaos-first-boot` shows the condition skipped).
10. Unsupported card check (optional, older NVIDIA GPU): install and confirm
    `/var/log/mahaos/hardware.log` says the legacy branch is AUR-only and no
    `nvidia-*` package is installed; the desktop should come up on `nouveau`.

Record the result (date, GPU model, PCI ID, kernel, `nvidia-smi` output,
screenshots/logs) in `tests/evidence/` and update the status table in
`documentation/real-hardware-checklist.md`. Until then the NVIDIA path stays
**IMPLEMENTED (untested)**.

## Performance defaults (M5 part 4)

`hw-apply.sh` (`hw_apply_performance`) runs at install time and again on first
boot inside `hw_apply_plan`, so the same idempotent decisions apply to both
stages and are logged in `/var/log/mahaos/hardware.log`:

- **zram swap**: `/usr/share/mahaos/defaults/zram-generator.conf` is installed
  to `/etc/systemd/zram-generator.conf` (`[zram0] zram-size = min(ram / 2,
  8192)`, zstd, swap priority 100). `zram-generator` creates `/dev/zram0` at
  boot; no disk swap partition is used.
- **power-profiles-daemon**: `power-profiles-daemon.service` is enabled on
  every machine unless `tlp` or `tuned` is already installed (the two power
  daemons conflict, so the decision is logged and skipped instead).
- **thermald**: `thermald.service` is enabled only on **Intel bare metal**
  (`hw_thermal_decision` in `hw-detect.sh`). It is skipped in virtual machines
  and on AMD/other CPUs, with the reason in the log. `thermald` is shipped on
  the ISO (`iso/packages/desktop.txt`).

The unit tests cover the CPU vendor and thermald decision
(`tests/hw/test-hw-detect.sh`). In the QEMU test VM `verify-installed.sh`
checks that zram0 swap is active, `power-profiles-daemon` is enabled and
active, and thermald was skipped with the virtual-machine reason.

## Limitations

- Legacy NVIDIA branches are not shipped (AUR-only on Arch).
- The first boot service is idempotent and only runs once; a hardware change
  after first boot (for example adding an eGPU) is not detected again. Run
  `sudo mahaos-first-boot` manually after removing the marker only if needed
  (not supported).
- Secure Boot is not supported by the ISO, so the unsigned `nvidia-open`
  modules need Secure Boot off (same as the rest of MahaOS).
- Hybrid PRIME setup installs `nvidia-prime` but does not write an Xorg
  configuration; `prime-run` offload works, and display-manager output
  routing on exotic laptop layouts is not tested.
