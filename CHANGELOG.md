# Changelog

All notable changes to MahaDevan's OS (now MahaOS). Format loosely follows Keep a Changelog.

## [Unreleased]

### Renamed (2026-12-15): MahaDevan's OS / mahadevanos -> MahaOS / mahaos
- **One-pass rename of the project.** Display name `MahaOS`, technical slug `mahaos`. Packages `mahadevanos-{branding,settings,learning,bootpad}` became `mahaos-*`; the local repo, its database and the pacman.conf stanza became `mahaos-local`; paths `/usr/share/mahadevanos`, `/usr/share/doc/mahadevanos`, `/usr/lib/mahadevanos` became `mahaos`; commands and hooks, `profile.d` and skel files, the SDDM/Plymouth/GRUB themes, Calamares branding and slideshow, desktop launchers, kitty theme name, shell branding and `os-release` (`NAME="MahaOS"`, `ID=mahaos`, `ID_LIKE=arch`) all changed with it. The ISO is now `mahaos-<date>-x86_64.iso` with label `MAHAOS_YYYYMM`, and the GRUB bootloader ID and menu title are `MahaOS`. `mhelp` and `mahashell` keep their names.
- **Old test disks were regenerated.** The GRUB bootloader ID and the local repo name changed, so the old `build/*.qcow2` disks cannot be reused. Old packages and the old ISO were removed; packages and the ISO were rebuilt and the GUI install, both-kernel boot, snapshot and rollback tests were rerun.

### Fixed (2026-12-08): the ISO build, the boot branding and the GUI test's OCR
- **The ISO build compressed the host's live `/proc` into the squashfs.**
  `mahadevanos-settings` installed `/etc/snapper/configs/root`, so the live ISO
  carried an active snapper configuration. During `pacstrap` snap-pac's
  post-transaction hook ran inside the build chroot, where snapper cannot
  snapshot anything, failed with `fatal library error, lookup self`, and left a
  process holding the chroot's `/proc`. arch-chroot's `umount` then failed with
  `target is busy`; mkarchiso does not check that result and went on to compress
  `/proc` — including `/proc/kcore`, which reports 140 TB — into the image. The
  build sat at 8 % for 45 minutes with the sfs already at 7.2 GB
  (`build/logs/proc-busy-diag.txt` shows mksquashfs holding
  `airootfs/proc/kcore`). The configuration is now a staged default
  (`/usr/share/mahadevanos/defaults/snapper-root`) that
  `installer/postinstall/40-snapshots.sh` installs into the target, so the build
  chroot never has a snapper configuration, and `scripts/build-iso.sh` now fails
  the build when its log shows `target is busy` or `airootfs/proc/`. The same
  ISO rebuilt in about ten minutes with zero `/proc` entries.
- **The GRUB menu's hint line sat on top of the artwork.** The
  "Use the Snapshots submenu…" label was at 80 % screen height, exactly where
  `background.png` draws the logo wordmark, so both were unreadable
  (`tests/evidence/2026-12-08/installed-boot/002-t4s.png`). It is at 90 % now.
- **The Plymouth logo was a fixed pixel size.** At 1280x800 the card clipped the
  wordmark in the background (`…/installed-boot/005-t10s.png`); it is now scaled
  to 46 % of the screen height, so the artwork stays clear from 720p to 4K.
- **The GUI install test could not see two pages it was looking at.**
  `scripts/qemu-gui.py` matched only `--psm 6` OCR, which reads the partition
  page's radio row as `o [@] CFrasedisk` and never matched `Erase disk`; a second
  pass with `--psm 11` is matched too, and the text that matched is what gets
  returned (the caller re-checks it). `test-install-gui.sh` also demanded the
  literal `btrfs` on the summary page, which OCR reads as `brfs`; that check now
  accepts both spellings.
- **`--boot-installed --kernel both` sometimes booted the wrong kernel.**
  `scripts/qemu-serial-run.py` sent the GRUB arrow keys as soon as the title
  `GNU GRUB` appeared, before GRUB drew the entry list; in one run the keys were
  lost and the default kernel booted when entry 3 (linux-lts) was asked for. The
  driver now waits for the entry text (`with Linux`) before it sends keys, and
  the two-kernel boot passes in one run.

### Fixed (2026-12-07): what booting the first M4 ISO found
Everything below was invisible to the offline checks and only showed up with the
shell running in a QEMU guest (`tests/desktop/qemu-shell.py`,
evidence in `tests/evidence/2026-12-07/m4/`).
- **The bar had no shell.** `shell.qml` gave the root `Scope` the id `shell`, and
  `Bar`/the popups declare `property var shell`; inside those delegates the id was
  shadowed, so `shell: shell` assigned the property to itself. `Bar.qml` logged
  `TypeError: Cannot read property 'launcherOpen' of undefined` and every panel
  click did nothing. The root id is now `root`.
- **Every keybind that opens a panel failed.** `qs ipc call mahashell …` needs the
  config path: without it the CLI answers "Could not find default config
  directory or shell.qml in any valid config path". `50-binds.lua` now calls
  `qs -p /usr/share/mahadevanos/quickshell/shell.qml ipc call mahashell …`.
- **The panel's right-hand cluster was blank.** `Quickshell.iconPath(name, true)`
  returned an empty string for every name (`system-shutdown`, `start-here`,
  `audio-volume-high`, …): Qt resolved no icon theme at all in the session, and
  neither Adwaita nor Papirus was consulted. The controls the shell owns now draw
  Nerd Font glyphs (`Theme.js`), and `ttf-jetbrains-mono-nerd` is in
  `iso/packages/desktop.txt` — kitty.conf had been naming that font all along
  without it ever being installed.
- **`BarClock` broke its own layout:** a `MouseArea` with `anchors.fill` was a
  child of a `Row` ("Row will not function"). The clock's root is now an `Item`
  with the click target beside the `Row`.
- **The wallpaper picker claimed there were no wallpapers.** It parsed
  `cat …; echo ---; ls …` by splitting on `"\n---\n"`; on a fresh account nothing
  has been picked yet, `cat` prints nothing, the output starts at `---` and the
  split matched nothing. It now emits `CURRENT:` and reads line by line.
- **Notification popups never went away.** They now expire after 8 s (urgency 2
  stays until dismissed).
- **Lock did not lock.** `loginctl lock-session` has no listener here, so
  SUPER + SHIFT + L and the Lock button left the screen open. Both start
  `hyprlock` directly (verified: the greeter locks and unlocks with the real
  password).
- **The clipboard history was never filled.** Nothing ran
  `wl-paste --watch cliphist store`, so the panel could only ever be empty;
  `60-autostart.lua` now starts the text and image watchers.
- **`mahadevanos-reset-hyprland` moved the user's own files aside.** It replaced
  the whole directory; it now moves only the files the package ships and leaves
  everything else (`modules/99-mine.lua`, own scripts) in place and loading.
- **The installed system had no panel.** `99-cleanup.sh` ended with
  `rm -rf /usr/share/mahadevanos`, which was installer-only when it was written.
  That directory now also holds the packaged MahaShell (`quickshell/`), so every
  Calamares install deleted the shell the session autostarts — the live ISO had
  a panel and the installed disk would not. Caught by the install rehearsal,
  which now requires `quickshell/shell.qml` in the target; cleanup removes only
  the installer-only `calamares/` and `postinstall/` trees.
- **The installed GRUB menu used the plain fallback.** The theme is packaged in
  `/boot/grub/themes/mahadevanos`, and mkarchiso empties `/boot` before building
  the squashfs, so it never reached the installed system although `GRUB_THEME`
  pointed at it; `customize_airootfs.sh` now keeps a copy outside `/boot` and
  `postinstall/10-mkinitcpio.sh` restores it before `grub-mkconfig`. Separately,
  `GRUB_TERMINAL_OUTPUT=console serial` kept GRUB in text mode, where a theme can
  never render — it is `gfxterm serial` now. The theme also referenced sliced
  pixmaps (`select_*.png`, `terminal_box_*.png`) that were never shipped and made
  GRUB reject it, so it is text-only (colors and background).
- **The boot splash was drawn on the serial console.** With `console=ttyS0` on the
  kernel command line Plymouth binds to it and renders the theme as text, leaving
  the screen with the plain systemd log. `plymouth.ignore-serial-consoles` is now
  part of the command line (`configs/grub/grub-defaults` and Calamares' `grubcfg`
  kernel params).
- **Dolphin was missing the terminal panel and the Git plugin:** `ShowTerminalPanel`
  plus `konsole` (libkonsolepart) and `dolphin-plugins` in the ISO package list.

### Added (2026-12-06): MahaShell desktop and branding (M4)
- **MahaShell** — a Quickshell 0.3.2 shell (`configs/quickshell/`, 11 QML files)
  shipped by `mahadevanos-settings` to `/usr/share/mahadevanos/quickshell/` and
  started by `60-autostart.lua`. It provides the bar (workspaces from
  `Quickshell.Hyprland`, clock, system tray, Wi-Fi/Bluetooth/volume/battery),
  the application launcher (`DesktopEntries`), notification popups and a
  notification centre, quick settings, clipboard history (`cliphist`),
  screenshot and screen recording (`grim`/`slurp`, `wf-recorder`), a wallpaper
  picker, and a hyprlock lock screen. Every control reads or writes live state:
  NetworkManager and BlueZ through Quickshell's services, the default PipeWire
  sink for volume, UPower for the battery, `loginctl`/`systemctl` for the
  session. `configs/quickshell/UPSTREAM.md` records the pinned toolkit version,
  its LGPL-3.0 licence and the upstream shells that were evaluated before
  writing our own.
- `qs ipc call mahashell launcher|settings|clipboard|wallpaper|center|close` is
  the one IPC target the keybinds use.
- **Hyprland config split into modules** (`/etc/xdg/hypr/modules/`: monitors,
  environment, look, input, binds, autostart, rules) behind a loader that
  `pcall`s each one, so a broken section cannot take the session down, plus
  `mahadevanos-reset-hyprland` (SUPER + SHIFT + ALT + R) to restore the shipped
  files and `/etc/xdg/hypr/hyprlock.conf` for the lock screen.
- **Branding:** the MahaDevan SDDM greeter theme (our `Main.qml` on SDDM's
  `SddmComponents 2.0` widgets, wallpaper background, clock, power/session
  controls), selected by `/etc/sddm.conf.d/10-mahadevanos.conf`; Plymouth is now
  enabled on the installed system (`plymouth` hook after `udev`, the branded
  theme selected before `mkinitcpio -P`, `splash` in the installed kernel
  command line).
- `mahadevanos-learning`: `/usr/share/doc/mahadevanos/desktop.md` and
  `mhelp desktop` — the panel, launcher, notifications, clipboard, wallpapers,
  locking and what to do when the desktop misbehaves.
- `documentation/desktop.md` (technical) and `tests/desktop/check-shell.sh`: the
  offline M4 test (every QML file parses with `qmllint`, the loader and
  `modules/` agree, every bind is documented, the repair script and keybind
  exist, the greeter theme declares `Theme-API=2.0` and logs in, the ISO carries
  `quickshell`/`cliphist`/`hyprlock`/`wf-recorder`/`plymouth`, and `mhelp desktop`
  prints the guide). 54 checks.
- New packages in `iso/packages/desktop.txt`: `quickshell`, `cliphist`,
  `hyprlock`, `wf-recorder`, `libnotify`, `plymouth`.

### Added (2026-12-06): snapshots, snapshot boot and rollback (M3)
- `mahadevanos-settings` ships `/etc/snapper/configs/root` with bounded retention:
  `NUMBER_LIMIT=10`, `NUMBER_LIMIT_IMPORTANT=5`, timeline 5 hourly / 7 daily /
  2 weekly / 1 monthly / 0 yearly, a 30-minute `*_MIN_AGE` so the snapshot taken
  during a bad update is not deleted while it is needed, and `SPACE_LIMIT=0.5` /
  `FREE_LIMIT=0.2` so a filling disk triggers cleanup instead of becoming
  unusable.
- `mahadevanos-snapshot-guard` (+ `mahadevanos-snapshot-guard.timer`): marks the
  newest snapshot `cleanup-algorithm=number` + `important=yes` and releases the
  previous anchor, so snapper's number *and* timeline algorithms can never
  delete the last known-good snapshot while anchors still cannot pile up. State
  in `/var/lib/mahadevanos/snapshot-anchor`; runs five minutes after boot and
  hourly (before `snapper-cleanup.timer`) and once at the end of the install.
- `installer/postinstall/40-snapshots.sh` creates the snapper config in the
  target, enables `snap-pac`, `grub-btrfsd` and the guard timer with
  `systemctl --root=/`, runs every snapper call with `--no-dbus` (there is no
  snapperd during the install), inserts the `grub-btrfs-overlayfs` mkinitcpio
  hook **last** in `HOOKS`, and takes the first snapshot and anchor before the
  install ends; `99-cleanup.sh` re-enables snap-pac afterwards and `25-sudo.sh`
  adds the wheel rule snapper needs.
- GRUB: the grub-btrfs **Snapshots** submenu after the kernel entries, `linux`
  as entry 0, `linux-lts` as the visible fallback (entry 3), and
  `GRUB_TIMEOUT=5` with `GRUB_TIMEOUT_STYLE=menu` so the menu is shown and
  readable rather than skipped.
- `mahadevanos-learning`: `/usr/share/doc/mahadevanos/recovery.md` and
  `mhelp recovery`, so the beginner guide is on the installed system.
- `documentation/recovery/`: `README.md` (layout, what enforces retention, how to
  rebuild the menu), `boot-snapshot.md` (boot a snapshot read-only through the
  overlay), `rollback.md` and `repair-grub.md`. Rollback is documented as rename
  `@` to `@.broken`, snapshot `@snapshots/<N>/snapshot` to `@`, clear the
  read-only flag, then `mkinitcpio -P` + `grub-mkconfig`: once a snapshot is
  booted `/` is an overlay, so `snapper rollback` refuses to run.
- `tests/install/snapshots-check.sh` (`scripts/test-install-auto.sh
  --snapshots`) and `tests/install/snapshot-boot-check.sh` (`--snapshot-boot`),
  with `GRUB_DOWN`/`GRUB_RIGHT`/`GRUB_SUB_DOWN`/`GRUB_LEAF` support in
  `scripts/qemu-serial-run.py` and `scripts/test-install-auto.sh` so the QEMU
  test drives the serial menu top menu -> Snapshots -> snapshot -> kernel.

### Verified (2026-12-06) on `mahadevanos-2026.11.25-x86_64.iso`
- Phase A (`--snapshots`) on a GUI-installed qcow2 disk: reinstalling `linux`
  with pacman produced a pre/post snapshot pair, the guard marked the newest one
  `important=yes`, both appeared in the GRUB **Snapshots** submenu, and the
  system was then broken on purpose (`rm /usr/bin/kitty`, break marker); the
  menu plan was `down 15 right 1 subdown 1 leaf 2`.
- Phase B (`--snapshot-boot`) booted that snapshot from the submenu: `/` was an
  overlay whose lower layer was the snapshot, the snapshot stayed read-only,
  `/usr/bin/kitty` was back and the break marker absent, `@home` and
  `@snapshots` were untouched, and writes to `/` landed in the tmpfs upper
  layer. The documented rollback then turned the disk back into a working
  system: `@` re-snapshotted from the snapshot, fstab still mounting `subvol=/@`,
  `mkinitcpio -P` and `grub-mkconfig` regenerated, `/boot` still `C`-flagged and
  4096-aligned, both initramfs carrying the overlayfs hook, `linux` entry 0,
  `linux-lts` entry 3, the Snapshots submenu and a 5 s timeout still present.
- `--boot-installed --kernel both` booted the rolled-back disk twice and reached
  the login prompt on both kernels (`7.3.7-arch1-1` and `6.18.60-1-lts`), so the
  rollback keeps a bootable system on the default kernel and on the LTS fallback.

### Fixed (2026-12-06): the snapshot tests could not see the menu they were testing
- `tests/install/snapshot-boot-check.sh` demanded `subvol=@` in the restored
  fstab. Calamares writes the subvolume from `mount.conf` verbatim, i.e.
  `subvol=/@,defaults,noatime,compress=zstd:1`, so the check failed on every run
  although the rollback had worked. It now matches the `/` line itself, accepts
  either spelling, and prints that line into the evidence (a file-wide search
  would also have been satisfied by the `@home`/`@log`/`@snapshots` lines).
- `tests/install/snapshots-check.sh` counts top-level menu entries by brace depth
  (GRUB indents the kernel entries inside `if` blocks), regenerates `grub.cfg`
  and `grub-btrfs.cfg` before auditing them, parses snapshot numbers from
  snapper's plain table (`--csvout` quotes descriptions, which made every count
  0), and boots the snapshot grub-btrfs actually lists instead of a guess.
- `scripts/test-install-auto.sh` forwards the menu plan
  (`down N right R subdown M leaf L`) to `scripts/qemu-serial-run.py`, which
  opens the Snapshots submenu with Enter and then selects the snapshot row and
  the kernel leaf entry.

### Added (2026-11-23): learning material, generated shortcuts, /boot padding hooks
- `mahadevanos-learning` (package): `/usr/share/doc/mahadevanos/commands.md`
  (beginner command guide: one line and one example per command, plus safety),
  `network.md` (Ethernet, the Wi-Fi applet, `nmcli`, `nmtui`, hidden networks,
  static IPs, troubleshooting that matches the tools actually installed) and
  `shortcuts.md` (every binding, **generated** from the Hyprland config).
  Also `/usr/bin/mhelp` (`mhelp commands|keys|network` and `mhelp <word>`
  searching all three), `/etc/profile.d/10-mahadevanos-hint.sh` (one line, once
  per terminal session), `/etc/skel/practice/` with sample files and a README,
  and the `mahadevanos-shortcuts` / `mahadevanos-help` launcher entries.
- `mahadevanos-bootpad` (package): `/usr/bin/mahadevanos-padboot`, the alpm hook
  `95-mahadevanos-padboot.hook` (`boot/vmlinuz-*`, PostTransaction) and the
  mkinitcpio post hook `50-mahadevanos-padboot.sh`, so `/boot` stays a multiple
  of 4096 bytes after a kernel upgrade *and* after a manual `mkinitcpio -P`;
  regenerates `grub.cfg` when a kernel is missing from it.
- `scripts/gen-shortcuts.sh`: generates the shortcut sheet from
  `configs/hypr/hyprland.lua` + `configs/hypr/shortcuts.tsv` and fails when the
  two disagree (a bind without a description, or a description without a bind).
- `tests/docs/check-learning.sh`: offline test — sheet is current, the guides
  only teach packages the image installs, `mhelp` shows/searches/misses
  correctly, the hint prints once, and the padder aligns a file.
- `tests/install/padboot-check.sh` + `scripts/test-install-auto.sh --padboot`:
  on the installed disk, unaligns an initramfs, runs `mkinitcpio -P`, reinstalls
  the `linux` package with pacman and proves both hooks re-align `/boot`.
- `brightnessctl`, `playerctl` (the keys the sheet advertises) and `plocate`
  (`locate`) in `iso/packages/desktop.txt`; `man-db`/`man-pages` were already
  present and are now required by `mahadevanos-learning`.
- `documentation/learning-files.md`; `documentation/keybindings.md` is now a
  pointer to the generated sheet.

### Fixed (2026-11-23)
- Keybindings drifted from the config: the old list promised `SUPER + L` lock,
  `SUPER + V` clipboard and `SUPER + SHIFT + R` reload, none of which existed.
  `SUPER + SHIFT + R` (`hyprctl reload`) now really reloads, the sheet is
  generated, and the GUI test sends `Super + Q` in the live session and requires
  kitty plus the `mhelp` hint before the doc claims the bind works.
- Hyprland's "autogenerated config" banner (issue 27) is checked by a test now:
  the live session's Hyprland log must contain `hyprland.lua` and no
  `autogenerated` warning.

### Verified (2026-11-23) on `mahadevanos-2026.11.23-x86_64.iso`
- GUI install test: Super + Q opened kitty with the `mhelp` hint in the live
  session, Calamares installed, the post-install audit passed and `Restart now`
  rebooted the VM.
- `/boot` alignment on the installed system: `mkinitcpio -P` (post hook) and
  `pacman -S linux` (alpm hook) both re-padded `/boot`; the two-kernel boot test
  then passed on the upgraded `7.3.5-arch1-1` and on `6.18.60-1-lts`.
- Image contents checked from the built airootfs: the three guides, `mhelp`,
  the hint, the practice folder, the launchers, both hooks, dolphin and the
  kernel/initramfs images are present.

### Added
- Repository scaffold per blueprint v2: `iso/`, `installer/`, `packaging/`, `configs/`,
  `profiles/`, `scripts/`, `tests/`, `documentation/`, `branding/`.
- archiso profile `iso/profile/` with label `MAHADEVANOS_YYYYMM`, `os-release`
  (`ID=mahadevanos`, `ID_LIKE=arch`), pinned Arch Linux Archive `pacman.conf`,
  split package lists, live user, SDDM autologin, Calamares autostart, safe-graphics
  boot entry.
- Build scripts: `build-repo.sh`, `build-iso.sh`, `test-boot.sh`, `test-install.sh`,
  `checksum.sh`, `generate-package-list.sh`, `lib.sh`. Checksum + manifest generation
  and a repo-origin check that fails on non-Arch packages.
- Calamares offline installer configuration (`unpackfs` of `airootfs.sfs`), Btrfs
  subvolume layout, GRUB UEFI bootloader ID `mahadevanos`, post-install cleanup,
  mkinitcpio regeneration, keyring populate, mirrorlist, services.
- snapper + snap-pac + grub-btrfs configuration and GRUB defaults for snapshot booting.
- Post-install profiles for gaming, dev, virtualization, ai and the zen kernel.
- Documentation: host check, build, architecture, manual install test, snapshot
  recovery, known issues.

### Fixed (2026-11-22, second hand-clicked install: nothing was installed)
- `settings.conf` put `finished` at the end of the summary *show* list, so it sat
  between the summary page and the exec phase. Calamares keeps the phase order it
  is given and `FinishedViewStep` is `isAtEnd() == true` with `isNextEnabled() ==
  false`, so clicking Install jumped straight to "All done ... has been installed"
  and the exec phase was unreachable: no partitioning, no unpackfs, no bootloader,
  and the firmware then said `BdsDxe: No bootable option or device was found`.
  The sequence is now `show(welcome..summary)` -> `exec(...)` -> `show(finished)`.
- `quit-at-end` is now `false`. With `true`, `ViewManager::updateButtonLabels()`
  quits Calamares the instant the finished page is the last step, which hid the
  page and left its restart control inert.
- `finished.conf`: `restartNowMode: user-checked` and
  `restartNowCommand: "systemctl reboot"`, so Done really restarts into the
  installed system (it previously only closed the installer).
- `configs/grub/grub-defaults`: `GRUB_DISABLE_SUBMENU=y`, so `linux-lts` is a
  top-level fallback entry instead of being hidden in "Advanced options".
- **`error: loader/efi/linux.c:grub_cmd_linux:700:premature end of file`**: GRUB
  2.16 reads btrfs files block by block and skips the final partial block, so a
  kernel whose size is not a multiple of 4096 is always read short (measured with
  `grub-fstest`: 17,244,160 of 17,244,672 bytes, for both compressed and
  `chattr +C` copies). `installer/postinstall/10-mkinitcpio.sh` now pads every
  `/boot` file (both kernels, both initramfs) to a 4096-byte multiple after
  `mkinitcpio -P` and fails the install if one is unaligned. `grub-fstest` then
  reads both kernels completely and both boot.
- `grubcfg.conf`: the installed command line is
  `quiet nowatchdog zswap.enabled=0 console=tty0 console=ttyS0,115200`, so the
  installed system has a login prompt on a serial console (GRUB already used
  serial, and systemd's getty generator follows `console=`).
- New `scripts/test-install-gui.sh` (+ `scripts/qemu-gui.py`): drives the real
  Calamares pages in QEMU through the monitor's `sendkey`/`screendump`, reads
  them back with tesseract, then audits the install from inside the live system
  (`tests/install/gui-install-audit.sh`): every queued job must start, both
  partitions must exist, the unpacked root must be populated, each module's
  effect must be on disk, and the restart control must reboot the machine.
- `tests/install/rehearsal.sh`: requires the sequence to be exactly
  show -> exec -> show(finished) with `quit-at-end: false`, at least 16 exec
  entries, coverage of every one of them, real content after unpackfs, and both
  partitions on the disk at the end.
- `scripts/qemu-serial-run.py`: nudges a getty that printed its prompt before the
  client connected, and reuses a shell a previous run left open.

### Fixed (2026-11-22, first hand-clicked install findings)
- `displaymanager.conf`: `services:` is not a Calamares 3.4.2 key; replaced with
  `displaymanagers: [sddm]` and `basicSetup: false`. This was the 75% install
  failure (“No display managers selected for the displaymanager module”).
- Installed `/boot` is zstd-compressed btrfs, which GRUB cannot read reliably
  (“premature end of file /@/boot/vmlinuz-linux-lts”). `/boot` is now marked
  NOCOW/no-compression before the kernels are written, kernels are restored from
  `/usr/lib/modules/<kver>/vmlinuz`, and a kernel under 5 MiB fails the install.
- `linux` is the default GRUB entry (`GRUB_TOP_LEVEL`), `linux-lts` stays as the
  fallback.
- The `finished` module is in the show sequence (`finished.conf`), so the install
  ends with a working restart button instead of a stuck 100% page.
- `initialPartitioningChoice: erase`, a maximized installer window
  (`windowExpanding: fullscreen`) and removal of stale
  `/tmp/calamares-root-*` mounts so “Erase disk” is offered and preselected.
- Module configs corrected against the 3.4.2 schemas: `fstab.conf`
  (`tmpOptions`), `grubcfg.conf` (`kernel_params`), `users.conf` (`user.shell`),
  `welcome.conf` (`requirements`), plus explicit `mandatory:` on every
  `services-systemd` unit.
- Tests: `tests/install/rehearsal.sh` audits every module config against the
  Calamares 3.4.2 schema and runs the full exec sequence; the installed-disk test
  boots both kernels, asserts kernel sizes above 5 MiB and checks that GRUB reads
  them byte-identically.

### Known limitations
- The ISO has not been built in this checkout: the host lacks `archiso`, `devtools`,
  `shellcheck` and `squashfs-tools`.
- `calamares` and `ckbcomp` are not yet present in `repo/`; `build-repo.sh` builds
  them from the AUR in a clean chroot.
- NVIDIA proprietary drivers, LUKS encryption and install-alongside-Windows are
  experimental/deferred (M5 and later).
