# USB and laptop test guide (M6)

This guide merges the M6 real-hardware checklist with the step-by-step USB
write, Secure Boot, Windows/BitLocker and install instructions. You run these
steps yourself on your AMD laptop (Ryzen 5 5600H / RX 6500M). The agent never
writes to a USB stick, a real disk or the laptop's firmware.

Status: these hardware items are `IMPLEMENTED (untested)` or `PLANNED` until
you send back results. A row becomes `TESTED` only when a log, command output
or screenshot is filed under `tests/evidence/`.

---

## 0. Safety rules — read first

- **Your main Garuda install is not a test target.** Never choose the disk or
  partition that holds Garuda, your home directory or Windows.
- **Never guess a device name.** A wrong `/dev/sdX` or `/dev/nvme0n1` destroys
  data. Always identify the device with `lsblk` first (Step 2).
- **Back up** anything important before you touch firmware settings, the boot
  order or partitions. Have your Windows BitLocker recovery key ready
  (Step 4).
- **Choose your own target**: a separate physical disk is safest. A separate
  unused partition on the same disk is possible but more risky because the
  ESP/GRUB may be shared (Step 9).
- If any step feels unclear or a device does not match the size/model you
  expect: **stop and ask**. Do not continue "to see what happens".

---

## 1. What you need

- The built ISO `out/mahaos-2026.12.17-x86_64.iso` (about 3.1 GiB) and its
  `.sha256` and `.manifest.txt` from the clean build.
- A USB stick of at least 8 GB. **Everything on it will be erased.**
- Your AMD laptop (Ryzen 5 5600H / Radeon RX 6500M) with UEFI firmware.
- A separate disk (or an unused partition you choose) for MahaOS. Back it up.
- A second computer or your phone to read commands while the laptop is in
  firmware setup, if needed.

---

## 2. Verify the ISO before writing

On the build machine (or wherever you downloaded the ISO):

```bash
cd /home/mahadevannmp/Projects/MahaOS
sha256sum -c out/mahaos-2026.12.17-x86_64.iso.sha256
```

If the ISO is signed (see `documentation/release/signing.md`):

```bash
gpg --verify out/SHA256SUMS.asc out/SHA256SUMS
( cd out && sha256sum -c SHA256SUMS )
gpg --verify out/mahaos-2026.12.17-x86_64.iso.asc out/mahaos-2026.12.17-x86_64.iso
```

Stop if any check fails. Do not write a failed ISO to USB.

---

## 3. Identify the USB stick with `lsblk` (loud warning)

**This is the most dangerous step.** Read every line before you write.

```bash
lsblk -o NAME,SIZE,MODEL,TRAN,MOUNTPOINT
```

Also useful:

```bash
lsblk -o NAME,SIZE,TRAN,MODEL,SERIAL
lsblk -f
```

How to recognise the USB stick:

- It has `TRAN=usb` (internal disks are usually `nvme` or `sata`; your main
  Garuda disk is probably `nvme0n1`).
- Its size matches your stick (for example `14.3G` for a 16 GB stick).
- Its model string matches the brand printed on the stick.
- A USB stick is a **whole disk**: `/dev/sda`, `/dev/sdb`, `/dev/sdc`, ….
  **Never** use a partition like `/dev/sdb1`, and never use `/dev/nvme0n1`.

**If you are not 100 % sure which device is the stick, stop now.** Unplug the
stick, run `lsblk -o NAME,SIZE,MODEL,TRAN` again, plug it back in, and see
which device appeared. Ask for help if it is still unclear. Never use a device
name copied from an example.

Optional extra check (read-only): `sudo fdisk -l /dev/sdX` must show the size
and model of your stick. If it shows Garuda partitions, you have the wrong
device: do not continue.

---

## 4. Before changing firmware: Windows / BitLocker warning

If this laptop has a Windows install, **read this before you change Secure
Boot or the boot order**.

- Changing Secure Boot, the firmware boot order, or the TPM state can make
  Windows ask for its **BitLocker recovery key** at the next boot.
- Get the recovery key **first**: sign in to the Microsoft account linked to
  the laptop and print/save the recovery key, or on Windows run:
  ```powershell
  manage-bde -status
  manage-bde -protectors -get C:
  ```
- Suspend BitLocker protection for the test if you prefer
  (`manage-bde -protectors -disable C: -rebootcount 2` on Windows as
  administrator; it re-arms after two reboots), or simply keep the recovery
  key at hand. Do not turn BitLocker off if you cannot back up the key.
- **Do not install MahaOS into a Windows partition**, do not resize NTFS from
  the MahaOS installer, and do not disable Windows Fast Startup/hibernation
  unless you know what you are doing. MahaOS installs only to the disk or
  partition you select in Calamares.
- If Windows uses BitLocker and you later turn Secure Boot back on and Windows
  asks for the recovery key, enter the key from Step 4. If you do not have it,
  stop and recover it from the Microsoft account before changing anything.

---

## 5. Turn Secure Boot off (and how to turn it back on)

MahaOS does not support Secure Boot yet. The live USB and the installed system
will not boot while Secure Boot is on (the ISO and its unsigned kernel modules,
including `nvidia-open`, are rejected).

On the laptop:

1. Save your work and restart.
2. Open the firmware setup (BIOS/UEFI). Common keys on AMD laptops: `F2`,
   `Del` or `F10` during power-on; if Windows is installed you can also use
   Settings → System → Recovery → Advanced startup → UEFI Firmware Settings.
   The boot menu key is often `F12`, `F9`, `F11` or `Esc` (watch the screen
   while powering on).
3. Find **Security → Secure Boot** (or **Boot → Secure Boot**). Set it to
   **Disabled**. Some laptops ask to clear Secure Boot keys or set a setup
   password before the setting becomes editable; follow the on-screen prompt.
   Keep **UEFI** mode enabled (do not select Legacy/CSM).
4. Save and exit (usually `F10` → Yes). The laptop restarts.

**Turning Secure Boot back on later:** open the same firmware setup, set
**Secure Boot → Enabled**, save and exit. Windows should boot normally (enter
your BitLocker recovery key if Windows asks). MahaOS will **not** boot with
Secure Boot on; if you keep MahaOS installed, turn Secure Boot off again
before booting MahaOS. If you return to Garuda only, Secure Boot can stay on
if Garuda was installed with it on.

If changing Secure Boot triggers a BitLocker recovery screen in Windows:
enter the recovery key from Step 4 and Windows starts normally.

---

## 6. Boot the laptop from the USB stick

1. Insert the USB stick (before or right after power-on; a cold boot is more
   reliable).
2. Power on and open the firmware **boot menu** (often `F12`, `F9`, `F11` or
   `Esc`; watch the logo).
3. Choose the USB entry that says **UEFI: <your stick>** (not "Legacy" or
   "BIOS"). If there is no USB entry, open firmware setup and check Secure
   Boot is really off (Step 5) and USB boot is enabled.
4. In the MahaOS boot menu choose **MahaOS** (default) or **safe graphics** if
   the screen stays black or the desktop is broken. Safe graphics adds
   `nomodeset`; use it only for the live test or install if needed.
5. The live system logs in automatically as `liveuser` and starts Hyprland.
   Calamares opens by itself, maximized. Your real disks are visible inside
   the live system: do not partition anything until Step 9.

---

## 7. Test the live desktop before installing

Open a terminal with `SUPER + Q` (or `SUPER + Return`). Run the checks below
and tick PASS or FAIL. Record outputs to send back (Step 12). If a check
fails, write down the exact error and continue the safe checks.

### 7.1 Wi-Fi (network list + toggle)

```bash
nmcli device status
nmcli device wifi list
```

- Open quick settings from the panel (Wi-Fi row), scan, join your WPA2 home
  network, then toggle Wi-Fi off and on again.
- [ ] **PASS**  [ ] **FAIL** — Wi-Fi scans, joins, and the quick-settings
  toggle matches `nmcli` (send `nmcli device status` and `nmcli -f
  SSID,SIGNAL,SECURITY device wifi list` before/after; say whether Ethernet
  works too).

### 7.2 Audio output

```bash
wpctl status
wpctl status | sed -n '/Audio/,/Video/p'
```

- Play music or a system sound; check speakers and the headphone jack (and
  HDMI audio if you have a monitor/speaker attached).
- [ ] **PASS**  [ ] **FAIL** — Sound comes out of the speakers and the
  headphone jack re-switches when plugged in. (Send `wpctl status`,
  `lspci -nn | grep -i audio`, and say what device played and what you heard.)

### 7.3 Brightness (slider + keys)

```bash
brightnessctl max
brightnessctl info
```

- Drag the quick-settings brightness slider and press the brightness keys.
- [ ] **PASS**  [ ] **FAIL** — The panel brightness changes and follows the
  slider and keys. (Send `brightnessctl info`, output of
  `ls /sys/class/backlight`, and which keys worked.)

### 7.4 Volume (slider, keys, mute)

```bash
wpctl status
```

- Play audio, move the volume slider in quick settings, press the volume
  keys (`XF86AudioRaiseVolume` / `XF86AudioLowerVolume` / `XF86AudioMute`),
  and toggle mute.
- [ ] **PASS**  [ ] **FAIL** — Slider, keys and mute all act on the default
  PipeWire sink. (Send `wpctl status`, and say which of slider/keys/mute
  worked.)

### 7.5 Suspend and resume

```bash
systemctl suspend
```

- Close the lid or suspend as above, wait a few seconds, wake the laptop.
- [ ] **PASS**  [ ] **FAIL** — The laptop suspends, resumes, asks for the
  password (or unlocks), and Wi-Fi/audio still work after resume. (Send
  `journalctl -b | tail -100`, `sudo dmesg | tail -50` after resume, and say
  whether the screen/backlight, Wi-Fi and audio came back.)

### 7.6 Battery (UPower percentage and charging)

```bash
upower -e
upower -i "$(upower -e | grep BAT | head -1)"
```

- Check the quick-settings battery block on battery and with the charger
  connected.
- [ ] **PASS**  [ ] **FAIL** — Percentage and charging state match
  `upower`/`/sys/class/power_supply/BAT*`. (Send the `upower -i` output on
  battery and on AC, and a photo of the quick-settings battery block.)

### 7.7 Bluetooth (toggle + device list)

```bash
bluetoothctl show
bluetoothctl devices
```

- Toggle Bluetooth in quick settings, power the adapter on, and try to pair a
  mouse/headset (`bluetoothctl` → `scan on` → `pair <MAC>` → `connect <MAC>`).
- [ ] **PASS**  [ ] **FAIL** — The toggle matches `bluetoothctl show` and a
  device pairs/connects. (Send `bluetoothctl show`, the device model, and say
  what happened.)

### 7.8 GPU acceleration: `vulkaninfo` and `glxinfo`

```bash
lspci -nn | grep -Ei 'vga|3d|display'
vulkaninfo --summary 2>&1 | head -60
glxinfo -B 2>&1
```

- Expected on this laptop: AMD Radeon RX 6500M / integrated AMD Radeon
  (`1002:` vendor IDs) and RADV/Mesa drivers with hardware acceleration, not
  `llvmpipe`.
- Check that the Hyprland session is using the GPU (`hyprctl systeminfo` if
  available, or `glxinfo -B`/`vulkaninfo --summary`).
- [ ] **PASS**  [ ] **FAIL** — `vulkaninfo --summary` lists the AMD GPU and
  RADV; `glxinfo -B` shows an AMD/Mesa renderer and direct rendering, not
  software `llvmpipe`. (Send the full `lspci -nn` VGA lines, the
  `vulkaninfo --summary` output, the full `glxinfo -B` output, and
  `uname -r`.)

### 7.9 Power profiles

```bash
systemctl status power-profiles-daemon --no-pager
powerprofilesctl list
powerprofilesctl get
powerprofilesctl set performance
powerprofilesctl get
powerprofilesctl set balanced
```

- [ ] **PASS**  [ ] **FAIL** — `ppd` is enabled and active, profiles list
  `balanced`/`performance`/`power-saver`, and switching changes the active
  profile. (Send the commands' outputs and the profile shown before/after.)

### 7.10 zram swap

```bash
zramctl
swapon --show
cat /etc/systemd/zram-generator.conf
free -h
```

- [ ] **PASS**  [ ] **FAIL** — `/dev/zram0` exists with zstd and swap is
  active (`swapon --show` shows `/dev/zram0`, priority 100). (Send `zramctl`,
  `swapon --show`, `free -h`.)

### 7.11 Tray menus (EXPERIMENTAL)

The tray is experimental: no SNI app is started by the live ISO. Start one if
it is installed (for example `nm-applet &` or `blueman-applet &`), or open a
Qt/GTK app with a tray icon, click the tray icon in the panel and open its
menu.

- [ ] **PASS**  [ ] **FAIL** — The menu opens next to the icon and its items
  act. (Say which app you used, and send a screenshot or a clip of the
  terminal/panel if it fails. This item is `EXPERIMENTAL` either way.)

### 7.12 Nerd Font glyphs

```bash
fc-list | grep -i nerd | head
```

Open Kitty (`SUPER + Q`) and look at the panel icons; no empty boxes.

- [ ] **PASS**  [ ] **FAIL** — Panel and terminal glyphs render correctly.
  (Send a screenshot of the bar and terminal.)

### 7.13 Multi-monitor / scale (if you have a second screen)

Connect a second display and try `SUPER + P` (display modes) and
`hyprctl monitors`.

- [ ] **PASS**  [ ] **FAIL** — The panel appears on every output and modes
  apply. (Send `hyprctl monitors` and a photo; mark "not tested" if you have
  no second display.)

### 7.14 Laptop function keys

Press brightness, volume, mute and media keys.

- [ ] **PASS**  [ ] **FAIL** — Each key does the same action as the panel
  control. (List which keys worked and which did nothing.)

### 7.15 First-boot items on the live session (not applicable yet)

The first-boot service and `/var/log/mahaos/hardware.log` are installed-system
checks. Check them after installing (Step 10), not in the live session.

---

## 8. Hardware detection status (merged M5 checklist)

These rows from the old `documentation/real-hardware-checklist.md` stay
`IMPLEMENTED (untested)` until hardware results exist. On your AMD laptop the
NVIDIA, VirtualBox and VMware rows are "not applicable", and `thermald` is
expected to be **skipped on AMD**.

| Item | VM proved | Laptop check (pass/fail) | What to send back |
|---|---|---|---|
| AMD GPU with Mesa/Vulkan (RX 6500M) | No extra package selected (unit test); QEMU uses virtio | [ ] PASS [ ] FAIL — Step 7.8 `vulkaninfo --summary` + `glxinfo -B` show AMD/RADV, no `llvmpipe` | full `lspci -nn`, `vulkaninfo --summary`, `glxinfo -B`, `uname -r` |
| Wi-Fi quick-settings list + toggle | `Quickshell.Networking` reads NetworkManager; Wi-Fi toggle via IPC, no radio in headless VM | [ ] PASS [ ] FAIL — Step 7.1 joins home WPA2 and toggles off/on | `nmcli device status`, Wi-Fi list before/after, AP security type |
| Audio output (speakers/headphones/HDMI) | PipeWire running; no audio device in VM | [ ] PASS [ ] FAIL — Step 7.2 | `wpctl status`, `lspci -nn \| grep -i audio`, what played |
| Brightness slider + keys | `brightnessctl` wired, no backlight in VM | [ ] PASS [ ] FAIL — Step 7.3 | `brightnessctl info`, `ls /sys/class/backlight`, keys that worked |
| Volume slider, keys, mute | default PipeWire sink wired; no real codec in VM | [ ] PASS [ ] FAIL — Step 7.4 | `wpctl status`, which controls worked |
| Bluetooth toggle + pairing | `Quickshell.Bluetooth` shows "no adapter" in VM | [ ] PASS [ ] FAIL — Step 7.7 | `bluetoothctl show`, device model, pairing result |
| Battery / power profile | UPower block hides when no battery | [ ] PASS [ ] FAIL — Step 7.6 | `upower -i` on battery and AC, photo of quick settings |
| Suspend / resume | QEMU suspend differs from laptop S3 | [ ] PASS [ ] FAIL — Step 7.5 | `journalctl -b` tail after resume, what came back |
| Laptop function keys | VM has no ACPI hotkeys | [ ] PASS [ ] FAIL — Step 7.14 | list of working/dead keys |
| GPU acceleration in Hyprland | virtio-vga, virgl not enabled for test runs | [ ] PASS [ ] FAIL — Step 7.8 | `vulkaninfo`, `glxinfo`, `hyprctl systeminfo` if present |
| zram swap and power-profiles-daemon | QEMU: zram0 active, ppd enabled + active | [ ] PASS [ ] FAIL — Steps 7.9, 7.10 | `zramctl`, `swapon --show`, `powerprofilesctl list/get` |
| First-boot service + `/var/log/mahaos/hardware.log` | QEMU: marker, log section, skipped on second boot | [ ] PASS [ ] FAIL — Step 10 | `cat /var/log/mahaos/hardware.log`, `systemctl status mahaos-first-boot` after second boot |
| thermald decision (Intel only) | QEMU logs `skip: virtual machine (qemu)`; unit-tested | [ ] PASS [ ] FAIL (expected skipped on AMD) — check log says skipped, `systemctl is-enabled thermald` | `cat /var/log/mahaos/hardware.log \| grep -i thermal`, `systemctl is-enabled thermald` |
| Tray menus (`BarTray.qml` → `QsMenuAnchor`) | No SNI item in VM, no pointer in headless guest | [ ] PASS [ ] FAIL — Step 7.11 (EXPERIMENTAL) | app used, screenshot/result |
| Nerd Font glyphs after update | Rendered in VM screenshots | [ ] PASS [ ] FAIL — Step 7.12 | screenshot of panel + Kitty |
| Multi-monitor / scale | One virtio output in VM | [ ] PASS [ ] FAIL — Step 7.13 | `hyprctl monitors`, photo |
| NVIDIA Turing+ (`nvidia-open` + `nvidia-open-lts`, `nvidia_drm.modeset=1`) | Detection plan + offline package selection (unit test) only | [ ] N/A on this AMD laptop; test on an NVIDIA machine per `documentation/hardware-detection.md` | GPU model, PCI ID, `nvidia-smi`, `cat /sys/module/nvidia_drm/parameters/modeset`, both-kernel boot, snapshot rollback |
| Legacy NVIDIA (pre-Turing): nouveau stays, reason logged | Unit test classifies legacy | [ ] N/A (only if an old NVIDIA machine is available) | `/var/log/mahaos/hardware.log`, `pacman -Q \| grep nvidia` |
| Hybrid NVIDIA + Intel/AMD iGPU (`nvidia-prime`/`prime-run`) | Detection sets `prime=yes`, selects `nvidia-prime` (unit test) | [ ] N/A (only on a hybrid NVIDIA laptop) | `prime-run glxinfo -B`, desktop iGPU renderer |
| VirtualBox guest tools | Detection + offline repo (unit test) only | [ ] N/A (only if tested in VirtualBox) | log `hypervisor: virtualbox`, packages, `vboxservice` enabled |
| VMware guest tools | Detection + offline repo (unit test) only | [ ] N/A (only if tested in VMware) | log `hypervisor: vmware`, `vmtoolsd` enabled |

NVIDIA is **not supported** and must not be described as supported until a
real-hardware result exists.

---

## 9. Install to a separate disk or partition YOU choose

Do **not** install over Garuda, and do **not** install into a Windows
partition. Pick the target yourself and verify it twice.

### 9.1 Decide and verify the target

In the live session:

```bash
lsblk -o NAME,SIZE,MODEL,TRAN,FSTYPE,MOUNTPOINT
sudo fdisk -l            # read-only list; check models and sizes
```

- Main Garuda disk: write down its name, model and size here: `____________`
  (**never select it**).
- Target disk/partition: write down its name, model and size here:
  `____________`.
- Preferred: a **separate physical disk** with no important data (all of it
  can be erased). In Calamares choose **Erase disk** on that disk and confirm
  the disk name/model/size in the Calamares partition page before continuing.
  Calamares shows the selected disk; if it is not your target, click Back and
  stop.
- Alternative: a separate unused partition on a disk that also holds Garuda.
  Use **Manual partitioning** (advanced), select only that partition, keep
  every Garuda/Windows partition untouched, and be aware the ESP/bootloader
  may be shared or changed. If you are unsure, stop and ask; a separate disk
  is the safe route.
- Never use "Install alongside" auto-resize on Windows or Garuda.
- Leave **Encrypt system** unticked for the first real-hardware test. LUKS1 is
  `EXPERIMENTAL`; if you enable it, GRUB asks for a passphrase at boot, the
  initramfs asks again via Plymouth, and a lost passphrase means the data
  cannot be recovered.

### 9.2 Calamares pages

1. Welcome → locale → keyboard → timezone.
2. Partitioning: **Erase disk** on your chosen target **only** (check the
   selected disk name/size/model twice), Btrfs, no encryption. Or Manual
   partitioning on the unused partition you chose.
3. Users: create your account with a password; do not enable autologin.
4. Summary: read the **target disk and partitions** line out loud/visually
   compare with your `lsblk` notes. If it shows your Garuda or Windows disk,
   click Back and stop.
5. Install. It runs offline from the USB; it takes a few minutes.
6. On the finished page, leave "Restart now" checked and press Done. Remove
   the USB when the laptop powers off or before the next boot.

---

## 10. After the first boot (installed system)

Log in as the user you created. Run the same tests from Step 7 again on the
installed system (they should behave the same) and add:

```bash
cat /var/log/mahaos/hardware.log
systemctl status mahaos-first-boot --no-pager
cat /etc/os-release
uname -a
```

- [ ] **PASS**  [ ] **FAIL** — `/var/log/mahaos/hardware.log` records GPU
  vendors `amd`, zram, power-profiles-daemon and thermald skipped (AMD).
- [ ] **PASS**  [ ] **FAIL** — `mahaos-first-boot.service` ran on the first
  boot (`/var/lib/mahaos/first-boot.done` exists) and is skipped on the
  second boot (`systemctl status mahaos-first-boot` shows the condition
  skipped).
- [ ] **PASS**  [ ] **FAIL** — `cat /etc/os-release` shows `ID=mahaos`,
  `ID_LIKE=arch`; `uname -r` is `7.2.11-arch1-1` on the default entry.
- [ ] **PASS**  [ ] **FAIL** — Reboot and pick the `linux-lts` GRUB entry
  (`6.18.60-1-lts`); it boots to the login screen. (Both kernels are tested
  in QEMU; verify on the laptop.)
- [ ] **PASS**  [ ] **FAIL** — Network, audio and brightness still work after
  reboot.
- Optional snapshots check (do not roll back on the laptop until you have
  backups): `sudo snapper list` shows snapshots; reboot and open the **GRUB
  Snapshots** submenu (5 s timeout). Booting a snapshot read-only is safe
  (writes stay in RAM); leave rollback for a spare test machine or do it only
  after reading `documentation/recovery/rollback.md`.
- [ ] **PASS**  [ ] **FAIL** — Snapshot submenu appears and a snapshot entry
  boots read-only (`findmnt -no FSTYPE /` shows `overlay`).

---

## 11. Get back to your old system if the boot menu changes

- **Firmware boot menu** (usually `F12`, `F9`, `F11` or `Esc` at power-on):
  pick `Garuda` / `garuda` / `Windows Boot Manager` / your original entry.
- **GRUB changes on Garuda:** boot Garuda, then regenerate its menu:
  ```bash
  sudo grub-mkconfig -o /boot/grub/grub.cfg
  ```
  (Garuda's own GRUB is separate from MahaOS's; this restores entries in the
  Garuda menu, not the firmware order.)
- **Boot order / NVRAM entry changed:** open firmware setup → Boot → set your
  original entry first; or on Garuda list entries with `efibootmgr` (read-only)
  and set the old one first with your own judgement. Do not delete EFI entries
  you do not understand.
- **Garuda no longer boots from its old GRUB:** boot your Garuda USB/live
  media and follow Garuda's boot-repair/chroot instructions (do not run
  MahaOS recovery steps on Garuda's partitions).
- **Windows does not appear in the menu:** use the firmware boot menu and
  pick `Windows Boot Manager`. If Windows asks for BitLocker recovery, enter
  the key from Step 4.
- **MahaOS does not boot:** boot the USB again and use
  `documentation/recovery/repair-grub.md` for MahaOS only. Never point GRUB
  repair at Garuda's or Windows' partitions.
- If you later want Windows-only or Garuda-only boot back: firmware boot menu
  selects it; re-enable Secure Boot if you want it (Windows/Garuda only).

---

## 12. What to send back

Fill in the checklists above with PASS/FAIL. Send:

1. Date, laptop model, BIOS/UEFI version (`sudo dmidecode` or firmware screen
   string), and the ISO SHA-256 you used.
2. For each item in Steps 7 and 10: PASS/FAIL line plus the command output
   requested there. Save long outputs to files in the live session or after
   install if you can, then send them; photos of the screen are fine.
3. These saved files (from the installed system or live session):
   - `lspci -nn > lspci.txt`
   - `vulkaninfo --summary > vulkaninfo.txt 2>&1`
   - `glxinfo -B > glxinfo.txt 2>&1`
   - `wpctl status > wpctl.txt 2>&1`
   - `nmcli device status > nmcli.txt 2>&1`
   - `sudo cat /var/log/mahaos/hardware.log > hardware.log`
   - `journalctl -b > journal.log 2>&1` (after a suspend/resume or error)
   - `zramctl > zram.txt; swapon --show >> zram.txt; free -h >> zram.txt`
   - `powerprofilesctl list > ppd.txt; powerprofilesctl get >> ppd.txt`
   - `bluetoothctl show > bluetooth.txt`
   - `upower -i "$(upower -e | grep BAT | head -1)" > battery.txt`
   - `brightnessctl info > brightness.txt; ls /sys/class/backlight >> brightness.txt`
   - a screenshot of the panel/quick settings and Kitty (if glyph/tray
     fails).
4. Which disk/partition you selected for MahaOS (name, model, size) and
   whether Garuda/Windows still boot normally afterwards.
5. Anything unexpected: exact error text, whether it reproduced, and whether
   it happened in the live session, the installer or the installed system.

**Never send passwords, your GPG private key, a BitLocker recovery key in
public, or Wi-Fi passphrases.**

---

## 13. What the agent will do with your results

- Add your logs/screenshots to `tests/evidence/<date>/m6/hardware/` (do not
  commit them if they contain private data).
- Update the status rows in this file, `documentation/known-issues.md` and the
  M6 row of `README.md` from `IMPLEMENTED (untested)`/`PLANNED` to `TESTED`
  only where evidence exists.
- Fix defects at their root cause and rerun the affected tests.
- Keep `docs/release/known-issues.md` honest about anything still untested.
