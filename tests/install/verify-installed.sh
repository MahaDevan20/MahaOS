#!/usr/bin/env bash
# Runs as the ordinary installed user (tester, not root) on the installed disk.
# Everything here must work without privileges, which is itself part of the test:
# no passwordless sudo may exist.
set -uo pipefail

rc=0
fail() { echo "FAIL $*"; rc=1; }
ok()   { echo "ok: $*"; }

echo "--- identity"
id
id liveuser >/dev/null 2>&1 && fail "liveuser exists on the installed system" || ok "no liveuser"
[ "$(grep -c '^liveuser:' /etc/passwd)" = 0 ] && ok "no liveuser passwd entry" || fail "liveuser in /etc/passwd"
[ ! -e /home/liveuser ] && ok "no /home/liveuser" || fail "/home/liveuser exists"

echo "--- installer removed"
[ ! -e /usr/bin/calamares ] && ok "calamares binary absent" || fail "calamares binary present"
[ ! -e /usr/local/bin/mahaos-installer ] && ok "installer wrapper absent" || fail "installer wrapper present"
[ ! -e /etc/calamares ] && ok "/etc/calamares absent" || fail "/etc/calamares present"
pacman -Q calamares >/dev/null 2>&1 && fail "calamares package installed" || ok "calamares package not installed"

echo "--- no autologin, no passwordless sudo"
cat /etc/sddm.conf.d/*.conf 2>/dev/null
grep -rqsE '^[^#]*NOPASSWD' /etc/sudoers /etc/sudoers.d 2>/dev/null && fail "NOPASSWD rule present" || ok "no NOPASSWD rule"
if sudo -n true 2>/dev/null; then fail "sudo works without a password"; else ok "sudo requires a password"; fi

echo "--- desktop config"
[ -f /etc/xdg/hypr/hyprland.lua ] && ok "/etc/xdg/hypr/hyprland.lua present" || fail "hyprland.lua missing"
[ -f "$HOME/.config/hypr/hyprland.lua" ] && ok "user hyprland.lua from skel present" || fail "user hyprland.lua missing"
grep -rqsE 'mahaos-installer|calamares' /etc/skel /etc/xdg/hypr "$HOME/.config" 2>/dev/null \
  && fail "a desktop config still references the installer" || ok "no installer reference in desktop config"

echo "--- no live-only unit"
ls /etc/systemd/system/mahaos-liveuser.service 2>/dev/null && fail "live-only unit present" || ok "no live-only unit"
[ ! -e /etc/mahaos-live ] && ok "no live-session marker" || fail "/etc/mahaos-live present"
systemctl --failed --no-legend --no-pager | grep -q mahaos && fail "a mahaos unit failed" || ok "no failed mahaos unit"

echo "--- sudo works for this account (recovery needs it)"
if id -nG 2>/dev/null | tr ' ' '\n' | grep -qx wheel; then
  ok "$(id -un) is in wheel"
else
  fail "$(id -un) is not in wheel: sudo, and every documented recovery step, is unusable"
fi
# The real proof: the account's own password elevates. /etc/sudoers is root-only,
# so its contents cannot be read from here; running sudo can.
if [[ -n "${INSTALL_PASS:-}" ]]; then
  if printf '%s\n' "$INSTALL_PASS" | sudo -S -k true 2>/dev/null; then
    ok "sudo works with this account's password (wheel rule is live)"
  else
    fail "sudo refuses this account's password: no wheel rule, or the account is not in wheel"
  fi
fi
if sudo -n true 2>/dev/null; then
  fail "sudo succeeds without a password"
else
  ok "sudo needs a password (not a passwordless rule)"
fi

 echo "--- kernel and initramfs on disk"
ls -l /boot/vmlinuz-* /boot/initramfs-*.img 2>/dev/null || fail "kernel or initramfs missing in /boot"

# 2026-11-22: GRUB failed on the installed disk with
#   error: loader/efi/linux.c:grub_cmd_linux:700:premature end of file
#   /@/boot/vmlinuz-linux-lts
# The kernel file was complete after unpackfs; GRUB could not read it because
# /boot inherited btrfs compress=zstd:1. Both kernels must be present, larger
# than 5 MiB, and stored without btrfs compression (the `C` flag from
# `chattr +C /boot`, which postinstall/10-mkinitcpio.sh sets).
echo "--- kernels present, complete and uncompressed"
for kernel in linux linux-lts; do
  file="/boot/vmlinuz-$kernel"
  if [[ -s "$file" ]]; then
    size=$(stat -c %s "$file")
    if (( size > 5242880 )); then
      ok "$file is ${size} bytes (> 5 MiB)"
    else
      fail "$file is only ${size} bytes (expected more than 5 MiB)"
    fi
  else
    fail "$file is missing or empty"
  fi
done
boot_flags=$(lsattr -d /boot 2>/dev/null | awk '{print $1}')
if [[ "$boot_flags" == *C* ]]; then
  ok "/boot is marked NOCOW/no-compression (GRUB can read uncompressed kernels)"
else
  fail "/boot lacks the btrfs C flag (flags: ${boot_flags:-unreadable}); kernels may be zstd-compressed and unreadable by GRUB"
fi

# The disk is only known to boot if both kernels reach the login prompt; this
# script records which one it is running on so the host-side test can assert it.
echo "--- running kernel"
printf 'kernel release: %s\n' "$(uname -r)"
uname -v

# /boot/grub/grub.cfg is root-only (grub-mkconfig writes it 0600), and this
# script must run unprivileged. The entry order is therefore asserted where root
# is available: tests/install/rehearsal.sh (entry 0 must be vmlinuz-linux) and
# this boot test itself, which selects entry 0 and requires the regular linux
# release and entry 1 and requires the -lts release.
echo "--- GRUB configuration"
if [[ -e /boot/grub/grub.cfg ]]; then
  ok "grub.cfg present (root-only; entry order is proven by the boot selection)"
else
  fail "/boot/grub/grub.cfg is missing"
fi
# The ESP is mounted with umask=0077, so its contents are root-only and this
# script must stay unprivileged. tests/install/gui-install-audit.sh (root) checks
# EFI/mahaos/grubx64.efi and EFI/BOOT/BOOTX64.EFI; here the mount is what
# matters.
if findmnt -rn -o TARGET /boot/efi >/dev/null 2>&1; then
  ok "ESP mounted at /boot/efi (contents are root-only)"
else
  fail "/boot/efi is not a mount point"
fi

echo "--- learning material, offline (mahaos-learning)"
for doc in commands shortcuts network recovery; do
  f="/usr/share/doc/mahaos/$doc.md"
  if [[ -s "$f" ]]; then ok "$f ($(wc -c <"$f") bytes)"; else fail "$f is missing"; fi
done
if [[ -x /usr/bin/mhelp ]]; then
  mhelp_commands="$(mhelp commands 2>&1)"
  grep -q 'Linux commands for beginners' <<<"$mhelp_commands" \
    && ok "mhelp commands prints the guide" || fail "mhelp commands printed nothing"
  mhelp_keys="$(mhelp keys 2>&1)"
  grep -q 'Super is the Windows key' <<<"$mhelp_keys" \
    && ok "mhelp keys prints the shortcut sheet" || fail "mhelp keys printed nothing"
  grep -qi 'SUPER + Q' <<<"$mhelp_keys" \
    && ok "the shortcut sheet documents Super + Q" || fail "Super + Q missing from the sheet"
  mhelp_net="$(mhelp network 2>&1)"
  grep -q 'nmcli device wifi connect' <<<"$mhelp_net" \
    && ok "mhelp network prints the network guide" || fail "mhelp network printed nothing"
  mhelp_hit="$(mhelp 'pacman' 2>&1)"
  grep -q 'pacman -Syu' <<<"$mhelp_hit" && ok "mhelp <word> searches all pages" || fail "mhelp search found nothing"
  if mhelp zzzznotaword >/dev/null 2>&1; then fail "mhelp exits 0 when nothing matches"; else ok "mhelp reports a miss"; fi
else
  fail "/usr/bin/mhelp is missing"
fi
for entry in mahaos-shortcuts mahaos-help; do
  [[ -f "/usr/share/applications/$entry.desktop" ]] \
    && ok "$entry.desktop installed" || fail "$entry.desktop missing"
done

echo "--- practice folder for this account (from /etc/skel)"
if [[ -d "$HOME/practice" ]]; then
  ok "$HOME/practice exists"
  for f in README.md notes.txt todo.txt contacts.csv; do
    [[ -s "$HOME/practice/$f" ]] && ok "practice/$f present" || fail "practice/$f missing"
  done
else
  fail "$HOME/practice is missing: /etc/skel/practice did not reach a new account"
fi
[[ -s /etc/skel/practice/README.md ]] && ok "/etc/skel/practice/README.md present" || fail "/etc/skel/practice missing"

echo "--- terminal hint and man pages"
[[ -f /etc/profile.d/10-mahaos-hint.sh ]] && ok "hint installed in /etc/profile.d" || fail "hint missing"
if man -w ls >/dev/null 2>&1; then ok "man page for ls found ($(man -w ls))"; else fail "man-db/man-pages not working"; fi
grep -q 'Type mhelp for commands, shortcuts and network help.' /etc/profile.d/10-mahaos-hint.sh \
  && ok "hint text is the expected one-liner" || fail "hint text changed"

echo "--- Dolphin stays the file manager"
if command -v dolphin >/dev/null 2>&1; then ok "dolphin binary present"; else fail "dolphin is missing"; fi
pacman -Q dolphin >/dev/null 2>&1 && ok "dolphin package installed" || fail "dolphin package not installed"
[[ -f /usr/share/applications/org.kde.dolphin.desktop ]] && ok "dolphin launcher entry present" \
  || echo "note: org.kde.dolphin.desktop not found under /usr/share/applications"

echo "--- /boot alignment package"
[[ -x /usr/bin/mahaos-padboot ]] && ok "mahaos-padboot installed" || fail "mahaos-padboot missing"
[[ -f /usr/share/libalpm/hooks/95-mahaos-padboot.hook ]] \
  && ok "pacman hook installed" || fail "pacman hook missing"
[[ -x /usr/lib/initcpio/post/50-mahaos-padboot.sh ]] \
  && ok "mkinitcpio post hook installed" || fail "mkinitcpio post hook missing"
for f in /boot/vmlinuz-* /boot/initramfs-*.img; do
  [[ -f "$f" ]] || continue
  fs=$(stat -c %s "$f")
  if (( fs % 4096 == 0 )); then ok "$(basename "$f") is $fs bytes (aligned)"; else fail "$(basename "$f") is $fs bytes, not 4096-aligned"; fi
done

# M3: Btrfs snapshots and recovery. Everything here is checked without
# privileges; the root-only details (the snapper config, /.snapshots, grub.cfg)
# are asserted by tests/install/gui-install-audit.sh and the snapshot phases.
echo "--- snapshots and recovery"
for pkg in snapper snap-pac grub-btrfs btrfs-assistant kitty; do
  if pacman -Q "$pkg" >/dev/null 2>&1; then ok "package $(pacman -Q "$pkg")"; else fail "$pkg is not installed"; fi
done
for unit in grub-btrfsd.service snapper-timeline.timer snapper-cleanup.timer \
            snapper-boot.timer mahaos-snapshot-guard.timer; do
  state="$(systemctl is-enabled "$unit" 2>/dev/null)"
  if [[ "$state" == "enabled" ]]; then ok "$unit is enabled"; else fail "$unit is not enabled (state: ${state:-none})"; fi
done
[[ -x /usr/bin/mahaos-snapshot-guard ]] && ok "mahaos-snapshot-guard installed" \
  || fail "mahaos-snapshot-guard is missing"
[[ -f /usr/lib/systemd/system/mahaos-snapshot-guard.service ]] \
  && ok "the guard service unit is installed" || fail "the guard service unit is missing"
[[ -x /usr/bin/btrfs-assistant ]] && ok "btrfs-assistant installed" || fail "btrfs-assistant is missing"
[[ -f /usr/share/applications/btrfs-assistant.desktop ]] \
  && ok "btrfs-assistant has a launcher entry" || fail "btrfs-assistant.desktop is missing"
[[ -d /.snapshots ]] && ok "/.snapshots exists" || fail "/.snapshots is missing"
# snap-pac reads the first file and its hook is AbortOnFail (a missing file would
# abort every pacman transaction); systemd-helper reads the second, and without it
# the timeline/cleanup timers are no-ops and the retention limits never apply.
for conf in /etc/snapper/snapper /etc/conf.d/snapper; do
  if grep -qE '^SNAPPER_CONFIGS="[^"]*root' "$conf" 2>/dev/null; then
    ok "$conf lists the root snapper configuration"
  else
    fail "$conf does not list the root snapper configuration"
  fi
done
if grep -q 'grub-btrfs-overlayfs' /etc/mkinitcpio.conf; then
  ok "/etc/mkinitcpio.conf lists the grub-btrfs-overlayfs hook"
else
  fail "grub-btrfs-overlayfs is missing from /etc/mkinitcpio.conf"
fi
for img in /boot/initramfs-linux.img /boot/initramfs-linux-lts.img; do
  [[ -f "$img" ]] || { fail "$img is missing"; continue; }
  # mkinitcpio writes the images 0600, so this unprivileged run cannot read
  # them. tests/install/gui-install-audit.sh (root) and the snapshot boot itself
  # check the contents; here the mkinitcpio.conf hook above is the evidence.
  if [[ ! -r "$img" ]]; then
    echo "note: $(basename "$img") is root-only; its contents are checked by the GUI audit and the snapshot boot"
    continue
  fi
  if lsinitcpio "$img" 2>/dev/null | grep -q 'grub-btrfs-overlayfs'; then
    ok "$(basename "$img") carries the overlayfs hook (snapshots boot writable)"
  else
    fail "$(basename "$img") has no overlayfs hook: a snapshot boot would be read-only"
  fi
done
if [[ -s /usr/share/doc/mahaos/recovery.md ]]; then
  ok "recovery.md is installed ($(wc -c < /usr/share/doc/mahaos/recovery.md) bytes)"
else
  fail "recovery.md is missing from /usr/share/doc/mahaos"
fi
if [[ -x /usr/bin/mhelp ]]; then
  mhelp_recovery="$(mhelp recovery 2>&1)"
  if grep -q 'snapper' <<<"$mhelp_recovery"; then
    ok "mhelp recovery prints the recovery page"
  else
    fail "mhelp recovery printed nothing useful"
  fi
fi
# The whole M3 stack is useless if a normal user cannot even read the
# documentation about it, so the tests exercise it unprivileged from here.
snapper_list_out="$(snapper -c root list 2>&1)" || true
printf 'snapper -c root list (unprivileged): %s\n' "$(head -2 <<<"$snapper_list_out" | tr '\n' ' ')"

# No live-only leftovers from the installer, either.
[ ! -e /usr/lib/mahaos ] && ok "no /usr/lib/mahaos kernel stash" || fail "kernel stash left behind"

echo "--- M5 hardware detection and guest tools"
[[ -x /usr/bin/mahaos-first-boot ]] && ok "mahaos-first-boot installed" || fail "mahaos-first-boot missing"
[[ -f /usr/share/mahaos/hw-detect.sh ]] && ok "hardware detection library installed" || fail "hw-detect.sh missing"
[[ -f /usr/share/mahaos/hw-apply.sh ]] && ok "hardware apply helper installed" || fail "hw-apply.sh missing"
[[ -f /var/log/mahaos/hardware.log ]] && ok "hardware detection log exists" || fail "hardware.log missing"
if [[ -f /var/log/mahaos/hardware.log ]]; then
  grep -q '^hypervisor:' /var/log/mahaos/hardware.log && ok "hardware log records the hypervisor" || fail "hardware log has no hypervisor line"
  grep -q '^GPU vendors:' /var/log/mahaos/hardware.log && ok "hardware log records the GPU vendors" || fail "hardware log has no GPU vendors line"
  grep -q '=== MahaOS first-boot setup' /var/log/mahaos/hardware.log && ok "first-boot service ran and logged" || fail "first-boot service did not log a run"
fi
[[ -f /var/lib/mahaos/first-boot.done ]] && ok "first-boot service wrote its marker" || fail "first-boot marker missing"
state="$(systemctl is-enabled mahaos-first-boot.service 2>/dev/null)"
[[ "$state" == "enabled" ]] && ok "mahaos-first-boot.service is enabled" || fail "mahaos-first-boot.service is not enabled (state: ${state:-none})"
[[ -f /opt/mahaos-offline/mahaos-offline.db.tar.gz ]] && ok "offline package repository present" || fail "offline package repository missing"
grep -q ' nvidia-open-' /opt/mahaos-offline/OFFLINE_MANIFEST.txt \
  && ok "offline repository ships the NVIDIA open driver" || fail "offline repository has no nvidia-open package"
grep -q 'nvidia-drm.modeset=1' /proc/cmdline \
  && ok "kernel command line carries nvidia-drm.modeset=1" || fail "kernel command line lacks nvidia-drm.modeset=1"
virt="$(systemd-detect-virt 2>/dev/null || echo none)"
echo "detected hypervisor: $virt"
case "$virt" in
  qemu|kvm)
    for pkg in qemu-guest-agent spice-vdagent; do
      pacman -Q "$pkg" >/dev/null 2>&1 && ok "$pkg installed for the QEMU guest" || fail "$pkg missing in the QEMU guest"
    done
    for unit in qemu-guest-agent.service spice-vdagentd.service; do
      if [[ -L "/etc/systemd/system/multi-user.target.wants/$unit" ]] ||
         [[ "$(systemctl is-enabled "$unit" 2>/dev/null)" == "enabled" ]]; then
        ok "$unit enabled for boot"
      else
        fail "$unit is not enabled for boot"
      fi
    done
    ;;
  oracle)
    pacman -Q virtualbox-guest-utils >/dev/null 2>&1 && ok "virtualbox-guest-utils installed" || fail "virtualbox-guest-utils missing"
    ;;
  vmware)
    pacman -Q open-vm-tools >/dev/null 2>&1 && ok "open-vm-tools installed" || fail "open-vm-tools missing"
    ;;
esac
if compgen -G '/var/lib/pacman/local/nvidia-*' >/dev/null; then
  echo "note: NVIDIA packages installed: $(pacman -Qs '^nvidia-(open|utils|open-lts|lts|dkms)' | awk '/^local/ {print $2}') "
else
  ok "no NVIDIA driver stack installed on this non-NVIDIA GPU"
fi

echo "--- M5 optional setup profiles tool"
[[ -x /usr/bin/mahaos-setup ]] && ok "mahaos-setup installed" || fail "mahaos-setup missing"
setup_list="$(mahaos-setup --list 2>&1 || true)"
for prof in gaming dev virtualization ai zen-kernel aur-yay-bin; do
  grep -qw "$prof" <<<"$setup_list" \
    && ok "mahaos-setup --list shows profile $prof" || fail "mahaos-setup --list lacks profile $prof"
done
grep -q 'mahaos-setup' /usr/share/doc/mahaos/commands.md \
  && ok "commands.md documents mahaos-setup" || fail "commands.md does not mention mahaos-setup"
mhelp_setup="$(mhelp setup 2>&1 || true)"
grep -q 'mahaos-setup' <<<"$mhelp_setup" \
  && ok "mhelp setup shows the mahaos-setup guide" || fail "mhelp setup printed no mahaos-setup guide"

echo "--- M5 performance defaults"
[[ -f /etc/systemd/zram-generator.conf ]] && ok "zram-generator config installed" || fail "zram-generator config missing"
if [[ -f /etc/systemd/zram-generator.conf ]]; then
  grep -q '^\[zram0\]' /etc/systemd/zram-generator.conf && ok "zram0 is configured" || fail "zram0 section missing"
fi
if swapon --show=NAME --noheadings 2>/dev/null | grep -q 'zram0'; then
  ok "zram0 swap is active"
else
  fail "zram0 swap is not active"
fi
ppd_enabled="$(systemctl is-enabled power-profiles-daemon.service 2>/dev/null || true)"
[[ "$ppd_enabled" == "enabled" ]] && ok "power-profiles-daemon.service is enabled" || fail "power-profiles-daemon.service is not enabled (${ppd_enabled:-none})"
# graphical.target (and with it power-profiles-daemon, which is After=multi-user.target)
# can still be finishing when the serial login prompt appears; give it time.
ppd_active="$(systemctl is-active power-profiles-daemon.service 2>/dev/null || true)"
for _ in $(seq 1 30); do
  [[ "$ppd_active" == "active" ]] && break
  sleep 2
  ppd_active="$(systemctl is-active power-profiles-daemon.service 2>/dev/null || true)"
done
[[ "$ppd_active" == "active" ]] && ok "power-profiles-daemon.service is active" || { fail "power-profiles-daemon.service is not active (${ppd_active:-none})"; for u in graphical.target multi-user.target sddm.service power-profiles-daemon.service; do echo "$u=$(systemctl is-active "$u" 2>&1)"; done; systemctl --failed --no-pager --no-legend 2>&1 | head; systemctl list-jobs --no-pager 2>&1 | head -20; }
if [[ -f /var/log/mahaos/hardware.log ]]; then
  grep -q '^zram: ' /var/log/mahaos/hardware.log && ok "hardware.log records the zram setup" || fail "hardware.log lacks a zram line"
  grep -q '^power-profiles-daemon: ' /var/log/mahaos/hardware.log && ok "hardware.log records the power daemon decision" || fail "hardware.log lacks a power-profiles-daemon line"
  grep -q '^thermald: ' /var/log/mahaos/hardware.log && ok "hardware.log records the thermald decision" || fail "hardware.log lacks a thermald line"
fi
virt2="$(systemd-detect-virt 2>/dev/null || echo none)"
case "$virt2" in
  qemu|kvm)
    grep -q '^thermald: skip: virtual machine' /var/log/mahaos/hardware.log \
      && ok "thermald skipped in the QEMU guest" || fail "thermald was not skipped in the QEMU guest"
    ;;
  *)
    if grep -qi 'GenuineIntel' /proc/cpuinfo && [[ "$virt2" == "none" ]]; then
      thermald_state="$(systemctl is-enabled thermald.service 2>/dev/null || true)"
      [[ "$thermald_state" == "enabled" ]] && ok "thermald enabled on Intel bare metal" || fail "thermald not enabled on Intel bare metal"
    else
      grep -q '^thermald: skip:' /var/log/mahaos/hardware.log \
        && ok "thermald skipped on this non-Intel or virtual CPU" || fail "thermald decision missing"
    fi
    ;;
esac

 echo "--- installed system identity and filesystems"
cat /etc/os-release
grep -qx 'NAME="MahaOS"' /etc/os-release && ok "os-release NAME is MahaOS" || fail "os-release NAME is not MahaOS"
grep -qx 'PRETTY_NAME="MahaOS"' /etc/os-release && ok "os-release PRETTY_NAME is MahaOS" || fail "os-release PRETTY_NAME is not MahaOS"
grep -qx 'ID=mahaos' /etc/os-release && ok "os-release ID is mahaos" || fail "os-release ID is not mahaos"
grep -qx 'ID_LIKE=arch' /etc/os-release && ok "os-release ID_LIKE is arch" || fail "os-release ID_LIKE is not arch"
findmnt -no FSTYPE,OPTIONS / | head -1
findmnt -no FSTYPE /boot/efi
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS | grep -E 'vda|NAME'

# The 2026-11-21 defect produced three partitions (two ESPs) and an unformatted
# root. Exactly two partitions must exist, and they must be mounted.
echo "--- disk layout: one ESP + one Btrfs root"
mapfile -t parts < <(lsblk -ln -o NAME,TYPE /dev/vda | awk '$2 == "part" { print $1 }')
if (( ${#parts[@]} == 2 )); then
  ok "exactly 2 partitions on /dev/vda (${parts[*]})"
else
  fail "expected exactly 2 partitions on /dev/vda, found ${#parts[@]}: ${parts[*]:-none}"
fi
[ "$(lsblk -no FSTYPE /dev/vda1 2>/dev/null)" = "vfat" ] && ok "vda1 is vfat" || fail "vda1 is not vfat"
vda2_type="$(lsblk -no FSTYPE /dev/vda2 2>/dev/null || true)"
root_src="$(findmnt -no SOURCE / 2>/dev/null || true)"
root_src="${root_src%%\[*}"  # findmnt prints subvol=/@ as a [/@] suffix
[ "$(findmnt -no TARGET /dev/vda1 2>/dev/null)" = "/boot/efi" ] && ok "vda1 mounted at /boot/efi" || fail "vda1 not mounted at /boot/efi"
if [[ "$vda2_type" == "crypto_LUKS" || "$root_src" == /dev/mapper/* ]]; then
  ok "vda2 is LUKS (EXPERIMENTAL encryption)"
  luks_dump="$(printf '%s\n' "${INSTALL_PASS:-}" | sudo -S cryptsetup luksDump /dev/vda2 2>/dev/null || true)"
  grep -qE 'Version:[[:space:]]*1' <<<"$luks_dump" \
    && ok "vda2 is a LUKS1 container" || fail "vda2 is not LUKS1"
  case "$root_src" in
    /dev/mapper/*) ok "root (/) is on LUKS mapper $root_src" ;;
    *) fail "root (/) is not on a mapper: ${root_src:-none}" ;;
  esac
  dmdev="$(basename "$(readlink -f "$root_src")")"
  backing="$(ls "/sys/block/$dmdev/slaves" 2>/dev/null | tr '\n' ' ')"
  backing="${backing% }"
  [ "$backing" = "vda2" ] \
    && ok "the root mapper ($dmdev) sits on vda2" || fail "the root mapper is not backed by vda2: ${backing:-none}"
  [ "$(findmnt -no FSTYPE / 2>/dev/null)" = "btrfs" ] \
    && ok "unlocked root is btrfs" || fail "unlocked root is not btrfs"
  grep -qE '^HOOKS=.* block encrypt filesystems' /etc/mkinitcpio.conf \
    && ok "initramfs config has the encrypt hook" || fail "encrypt hook missing from mkinitcpio.conf"
  grep -q 'cryptdevice=UUID=' /proc/cmdline \
    && ok "kernel command line carries cryptdevice=UUID=" || fail "cryptdevice missing from cmdline"
else
  [ "$vda2_type" = "btrfs" ] && ok "vda2 is btrfs" || fail "vda2 is not btrfs"
  case "$(findmnt -no SOURCE / 2>/dev/null)" in
    /dev/vda2*) ok "root (/) is on vda2" ;;
    *) fail "root (/) is not on vda2" ;;
  esac
fi
size_mib=$(($(lsblk -bno SIZE /dev/vda1 2>/dev/null || echo 0) / 1048576))
if (( size_mib >= 1000 && size_mib <= 1040 )); then
  ok "ESP is ${size_mib}MiB"
else
  fail "ESP is ${size_mib}MiB, expected 1024MiB"
fi

echo "--- services"
systemctl is-enabled sddm.service 2>/dev/null
systemctl --failed --no-legend --no-pager

if (( rc )); then
  echo "VERIFY RESULT: FAILED"
else
  echo "VERIFY RESULT: PASSED"
fi
exit $rc
