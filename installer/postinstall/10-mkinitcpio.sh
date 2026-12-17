#!/usr/bin/env bash
# Runs inside the target chroot during install (Calamares shellprocess).
# Restore a normal initramfs setup: the live image's archiso hooks are invalid
# on an installed system and would make it unbootable.
set -euo pipefail

export LC_ALL=C

# GRUB 2.16's btrfs driver cannot read the final, partial block of a file: with
# both a zstd-compressed and a nodatacow /boot it returns
#   error: loader/efi/linux.c:grub_cmd_linux:700:premature end of file
#   /@/boot/vmlinuz-linux
# although the file is complete on disk. Measured on 2026-11-22 with the grub
# 2:2.16-1 that ships here: `grub-fstest DEV cp /@/boot/vmlinuz-linux out`
# returned 17,244,160 of 17,244,672 bytes (the last 512 bytes live in a btrfs
# tail extent that GRUB skips), while a copy padded to a whole 4096-byte block
# ("last,eof" extent) was read completely. Every file in /boot is therefore
# padded to a 4096-byte multiple at the end of this script; the kernel's EFI stub
# and the cpio reader stop at their own declared lengths, so trailing zeros are
# ignored.
# `chattr +C` (NOCOW, which also disables compression) keeps /boot a plain extent
# map; it must be set *before* the kernels and initramfs are written.
echo ":: [mahaos] disabling btrfs compression on /boot (GRUB cannot read zstd-compressed kernels)"
boot_fs="$(findmnt -no FSTYPE -T /boot 2>/dev/null || true)"
[[ -n "$boot_fs" ]] || boot_fs="$(findmnt -no FSTYPE -T / 2>/dev/null || echo unknown)"
if [[ "$boot_fs" == "btrfs" ]]; then
  chattr +C /boot 2>/dev/null || echo ":: [mahaos] WARNING: chattr +C /boot failed; GRUB may not read the kernel" >&2
else
  echo ":: [mahaos] /boot is on ${boot_fs}; no btrfs compression to disable"
fi

# The live squashfs has an empty /boot (mkarchiso deletes it before building the
# image), so the unpacked target has kernel modules but no kernel images.
#
# Authoritative source is the kernel package itself: both linux and linux-lts
# install /usr/lib/modules/<kver>/vmlinuz, which mkarchiso keeps. The copy that
# customize_airootfs.sh stashes in /usr/lib/mahaos/kernel is only a
# fallback, so a missing stash can no longer leave an empty /boot behind.
kernel_source() {
  local kernel="$1" path
  path="$(pacman -Ql "$kernel" 2>/dev/null | awk '$2 ~ /^\/usr\/lib\/modules\/.*\/vmlinuz$/ { print $2; exit }')"
  if [[ -n "$path" && -s "$path" ]]; then
    printf '%s\n' "$path"
    return 0
  fi
  path="/usr/lib/mahaos/kernel/vmlinuz-$kernel"
  if [[ -s "$path" ]]; then
    printf '%s\n' "$path"
    return 0
  fi
  return 1
}

echo ":: [mahaos] restoring kernel images"
for kernel in linux linux-lts; do
  # Remove any copy written before compression was disabled, then copy again so
  # the file on disk is definitely uncompressed.
  rm -f "/boot/vmlinuz-$kernel"
  if ! src="$(kernel_source "$kernel")"; then
    echo ":: [mahaos] ERROR: no vmlinuz for $kernel (checked /usr/lib/modules/*/vmlinuz and the live stash)" >&2
    exit 1
  fi
  install -Dm644 "$src" "/boot/vmlinuz-$kernel"
  size="$(stat -c %s "/boot/vmlinuz-$kernel")"
  if (( size < 5242880 )); then
    echo ":: [mahaos] ERROR: /boot/vmlinuz-$kernel is only ${size} bytes (source $src)" >&2
    exit 1
  fi
  echo ":: [mahaos] /boot/vmlinuz-$kernel ${size} bytes from $src"
done

# The GRUB theme is packaged under /boot/grub/themes/mahaos, but mkarchiso
# empties /boot before building the squashfs (the same reason the kernels above
# are restored), so the unpacked target has no theme and GRUB fell back to its
# plain menu. customize_airootfs.sh keeps a copy outside /boot; put it back now,
# before the bootloader module runs grub-mkconfig.
if [[ -d /usr/lib/mahaos/grub-themes/mahaos ]]; then
  echo ":: [mahaos] restoring the GRUB theme"
  install -d -m 755 /boot/grub/themes
  rm -rf /boot/grub/themes/mahaos
  cp -a /usr/lib/mahaos/grub-themes/mahaos /boot/grub/themes/
  for f in theme.txt background.png; do
    if [[ ! -s "/boot/grub/themes/mahaos/$f" ]]; then
      echo ":: [mahaos] ERROR: /boot/grub/themes/mahaos/$f is missing" >&2
      exit 1
    fi
  done
else
  echo ":: [mahaos] ERROR: the GRUB theme is missing from /usr/lib/mahaos/grub-themes" >&2
  exit 1
fi

echo ":: [mahaos] restoring /etc/mkinitcpio.conf"
cat >/etc/mkinitcpio.conf <<'EOF'
# Generated for the installed system by MahaOS post-install.
# btrfs is built into the module list so the root subvolume can be mounted
# before udev settles. On an encrypted root (M5 part 5, EXPERIMENTAL LUKS1)
# GRUB unlocks the partition and passes cryptdevice=... to the kernel; the
# encrypt hook below is added only in that case so the initramfs maps
# /dev/mapper/<mapper> before mounting the root subvolume.
#
# grub-btrfs-overlayfs (from grub-btrfs, the upstream-documented Arch setup) is the
# last hook: a snapshot booted from the GRUB "Snapshots" submenu is a read-only
# btrfs subvolume, and this late hook puts a tmpfs overlay on top so the system can
# still write to / (changes are discarded on reboot, like a live CD). Without it
# the snapshot boot panics or drops to an emergency shell as soon as anything
# writes to /. The hook only acts when the mounted subvolume is ro, so normal
# boots are untouched.
# plymouth sits right after udev (the Arch-recommended position: it needs the
# framebuffer device udev creates, and must start before the root filesystem is
# mounted so it can take over from the kernel without a flash).
MODULES=(btrfs)
BINARIES=()
FILES=()
HOOKS=(base udev plymouth autodetect microcode modconf kms keyboard keymap consolefont block filesystems fsck grub-btrfs-overlayfs)
COMPRESSION="zstd"
EOF

# Encrypted root (LUKS1, experimental): Calamares writes the root entry in
# /etc/fstab as /dev/mapper/<mapper>. The encrypt hook (after block, before
# filesystems) unlocks the LUKS1 container from the cryptdevice= kernel
# parameter that grubcfg puts on the kernel command line.
root_fs="$(awk '$2 == "/" { print $1; exit }' /etc/fstab 2>/dev/null || true)"
if [[ "$root_fs" == /dev/mapper/* ]]; then
  sed -i 's/ block filesystems / block encrypt filesystems /' /etc/mkinitcpio.conf
  echo ":: [mahaos] encrypted root ($root_fs): adding encrypt hook to the initramfs"
fi

# Remove the archiso presets the live image carries.
rm -f /etc/mkinitcpio.d/archiso.preset
for preset in /etc/mkinitcpio.d/linux.preset /etc/mkinitcpio.d/linux-lts.preset; do
  [[ -f "$preset" ]] || continue
  cat >"$preset" <<'EOF'
ALL_config="/etc/mkinitcpio.conf"
ALL_kver="/boot/vmlinuz-KERNEL"
PRESETS=('default' 'fallback')
default_image="/boot/initramfs-KERNEL.img"
fallback_image="/boot/initramfs-KERNEL-fallback.img"
fallback_options="-S autodetect"
EOF
done

# Rewrite the kernel placeholder in each preset with its real kernel version.
if [[ -f /etc/mkinitcpio.d/linux.preset ]]; then
  sed -i "s|KERNEL|linux|g" /etc/mkinitcpio.d/linux.preset
fi
if [[ -f /etc/mkinitcpio.d/linux-lts.preset ]]; then
  sed -i "s|KERNEL|linux-lts|g" /etc/mkinitcpio.d/linux-lts.preset
fi

# Plymouth (M4): select the branded splash before the initramfs is built, so the
# theme files are copied into it. `plymouth-set-default-theme` without -R only
# writes /etc/plymouth/plymouthd.conf; the mkinitcpio run below does the rebuild.
if command -v plymouth-set-default-theme >/dev/null 2>&1 &&
   [[ -f /usr/share/plymouth/themes/mahaos/mahaos.plymouth ]]; then
  echo ":: [mahaos] selecting the Plymouth theme"
  plymouth-set-default-theme mahaos
else
  echo ":: [mahaos] plymouth not installed; skipping the boot splash"
fi

echo ":: [mahaos] regenerating initramfs"
mkinitcpio -P

echo ":: [mahaos] initramfs done"

# GRUB reads files in whole blocks and skips a btrfs tail extent (see the note at
# the top): pad every /boot file to a 4096-byte boundary so its last extent is a
# normal "last,eof" block that GRUB reads to the end.
pad_to_block() {
  local file="$1" size rem pad
  [[ -s "$file" ]] || return 0
  size="$(stat -c %s "$file")"
  rem=$(( size % 4096 ))
  (( rem == 0 )) && return 0
  pad=$(( 4096 - rem ))
  head -c "$pad" /dev/zero >>"$file"
  sync
  echo ":: [mahaos] padded $file by $pad bytes to a 4096-byte boundary"
}

echo ":: [mahaos] aligning /boot files for GRUB's block reader"
for file in /boot/vmlinuz-* /boot/initramfs-*.img; do
  [[ -f "$file" ]] || continue
  pad_to_block "$file"
done

for kernel in linux linux-lts; do
  for file in "/boot/vmlinuz-$kernel" "/boot/initramfs-$kernel.img"; do
    [[ -f "$file" ]] || continue
    size="$(stat -c %s "$file")"
    if (( size % 4096 != 0 )); then
      echo ":: [mahaos] ERROR: $file is $size bytes, not a multiple of 4096; GRUB would read it short" >&2
      exit 1
    fi
    echo ":: [mahaos] $file $size bytes (aligned for GRUB)"
  done
done

echo ":: [mahaos] /boot is ready for GRUB"
