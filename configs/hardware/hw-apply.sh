#!/usr/bin/env bash
# Side-effect helper for the M5 hardware plan (hw-detect.sh).
# Requires root and /opt/mahaos-offline. Sourced by postinstall
# 50-hardware-detect.sh and by /usr/bin/mahaos-first-boot.
#
# Every installer call logs warnings instead of aborting the install: a missing
# offline package or a failed mkinitcpio must never leave the user without a
# system. The tests check the results (packages, initramfs, service state).
# shellcheck shell=bash

HW_OFFLINE_REPO="${HW_OFFLINE_REPO:-/opt/mahaos-offline}"
HW_LOG="${HW_LOG:-/var/log/mahaos/hardware.log}"

hw_log() { printf '%s\n' "$*" >>"$HW_LOG"; }

# hw_install_offline <package...>
hw_install_offline() {
  local pkgs=("$@") files=() p matches=()
  (( ${#pkgs[@]} )) || return 0
  for p in "${pkgs[@]}"; do
    shopt -s nullglob
    matches=( "$HW_OFFLINE_REPO/${p}"-*.pkg.tar.zst )
    shopt -u nullglob
    if (( ${#matches[@]} )); then
      files+=("${matches[0]}")
    else
      hw_log "WARNING: no offline package for $p in $HW_OFFLINE_REPO (skipped)"
    fi
  done
  (( ${#files[@]} )) || return 0
  hw_log "installing offline: ${pkgs[*]}"
  if pacman -U --noconfirm --needed "${files[@]}" >>"$HW_LOG" 2>&1; then
    hw_log "ok: installed ${pkgs[*]}"
    return 0
  fi
  hw_log "WARNING: pacman -U failed for ${pkgs[*]}"
  return 1
}

# hw_install_guest_tools <virt kind>
hw_install_guest_tools() {
  local virt="${1:-none}" pkgs=() unit
  case "$virt" in
    qemu|virtualbox|vmware) ;;
    *) return 0 ;;
  esac
  read -r -a pkgs <<<"$(hw_guest_packages "$virt")"
  if (( ${#pkgs[@]} )); then
    hw_install_offline "${pkgs[@]}" || true
  fi
  # Enable the guest agents when their packages shipped a unit. Some Arch
  # guest packages ship static units with an empty [Install] section
  # (qemu-guest-agent, spice-vdagentd), so `systemctl enable` fails; link those
  # into multi-user.target.wants so systemd starts them at boot.
  for unit in qemu-guest-agent.service spice-vdagentd.service \
              vmtoolsd.service vmware-vmblock-fuse.service vboxservice.service; do
    [[ -f "/usr/lib/systemd/system/$unit" ]] || continue
    # `systemctl enable` returns success for a static unit (empty [Install])
    # without creating any symlink, so check the wants link, not the exit code.
    systemctl --root=/ enable "$unit" >>"$HW_LOG" 2>&1 || true
    if compgen -G "/etc/systemd/system/*.wants/$unit" >/dev/null; then
      hw_log "enabled $unit"
    else
      mkdir -p /etc/systemd/system/multi-user.target.wants
      ln -sf "/usr/lib/systemd/system/$unit" \
        "/etc/systemd/system/multi-user.target.wants/$unit" >>"$HW_LOG" 2>&1 &&
        hw_log "linked static unit $unit into multi-user.target.wants" ||
        hw_log "WARNING: could not enable or link $unit"
    fi
  done
}

# hw_install_nvidia <generation> <packages> <modules yes|no>
hw_install_nvidia() {
  local gen="${1:-none}" pkg_list="${2:-}" modules="${3:-no}" pkgs=()
  local existing="" f size rem pad

  [[ "$gen" == "turing_plus" && -n "$pkg_list" ]] || return 0

  # Never install a second, conflicting NVIDIA stack. A matching stack that
  # is already installed is left alone (the script is idempotent).
  existing="$(pacman -Q 2>/dev/null |
    awk '$1 ~ /^nvidia-(open|utils|open-lts|open-dkms|lts|dkms)/ { print $1 }' |
    tr '\n' ' ')"
  if [[ -n "$existing" ]]; then
    hw_log "NVIDIA driver stack already present ($existing); not installing another"
    return 0
  fi

  read -r -a pkgs <<<"$pkg_list"
  hw_install_offline "${pkgs[@]}" || return 0

  if [[ "$modules" == "yes" ]] &&
     pacman -Q nvidia-open >/dev/null 2>&1 &&
     pacman -Q nvidia-open-lts >/dev/null 2>&1; then
    # nvidia-drm.modeset=1 is set in the GRUB cmdline (grubcfg.conf). The
    # modules have to be in the initramfs for early KMS on both kernels.
    if [[ -f /etc/mkinitcpio.conf ]] && ! grep -q 'nvidia_drm' /etc/mkinitcpio.conf; then
      sed -i 's/^MODULES=.*/MODULES=(btrfs nvidia nvidia_modeset nvidia_uvm nvidia_drm)/' \
        /etc/mkinitcpio.conf
      hw_log "NVIDIA initramfs modules: $(grep '^MODULES=' /etc/mkinitcpio.conf)"
    fi
    # GRUB 2.16 cannot read a btrfs tail extent; keep /boot aligned after every
    # mkinitcpio run (the mahaos-bootpad post hook normally does this).
    hw_log "rebuilding initramfs with the NVIDIA modules"
    if mkinitcpio -P >>"$HW_LOG" 2>&1; then
      for f in /boot/vmlinuz-* /boot/initramfs-*.img; do
        [[ -s "$f" ]] || continue
        size="$(stat -c %s "$f")"
        rem=$(( size % 4096 ))
        if (( rem != 0 )); then
          pad=$(( 4096 - rem ))
          head -c "$pad" /dev/zero >>"$f"
          sync
          hw_log "padded $f by $pad bytes after NVIDIA mkinitcpio"
        fi
      done
      hw_log "ok: initramfs rebuilt for both kernels"
    else
      hw_log "WARNING: mkinitcpio -P failed after the NVIDIA install"
    fi
  fi

  if pacman -Q nvidia-prime >/dev/null 2>&1; then
    hw_log "hybrid graphics: nvidia-prime installed (prime-run offload)"
  fi
  return 0
}


# hw_apply_performance <virt kind> [cpuinfo file]
# M5 part 4 performance defaults: zram swap config, power-profiles-daemon and
# (Intel bare metal only) thermald. Idempotent; logs every decision.
hw_apply_performance() {
  local virt="${1:-none}" cpuinfo_file="${2:-/proc/cpuinfo}"
  local cpuinfo unit decision conflict=""

  # zram swap: ship the config, zram-generator creates /dev/zram0 at boot.
  if [[ -f /usr/share/mahaos/defaults/zram-generator.conf ]]; then
    if [[ -f /etc/systemd/zram-generator.conf ]] &&
       cmp -s /usr/share/mahaos/defaults/zram-generator.conf /etc/systemd/zram-generator.conf; then
      hw_log "zram: /etc/systemd/zram-generator.conf already installed"
    else
      install -Dm644 /usr/share/mahaos/defaults/zram-generator.conf \
        /etc/systemd/zram-generator.conf >>"$HW_LOG" 2>&1 &&
        hw_log "zram: installed /etc/systemd/zram-generator.conf" ||
        hw_log "WARNING: could not install /etc/systemd/zram-generator.conf"
    fi
  else
    hw_log "WARNING: /usr/share/mahaos/defaults/zram-generator.conf missing (skipped)"
  fi

  # power-profiles-daemon conflicts with tlp/tuned; never enable two power
  # daemons on the same machine.
  unit=power-profiles-daemon.service
  if [[ -f "/usr/lib/systemd/system/$unit" ]]; then
    if pacman -Q tlp >/dev/null 2>&1 || pacman -Q tuned >/dev/null 2>&1; then
      hw_log "power-profiles-daemon: skipped, tlp/tuned is installed"
    else
      systemctl --root=/ enable "$unit" >>"$HW_LOG" 2>&1 || true
      if compgen -G "/etc/systemd/system/*.wants/$unit" >/dev/null; then
        hw_log "power-profiles-daemon: enabled $unit"
      else
        mkdir -p /etc/systemd/system/multi-user.target.wants
        ln -sf "/usr/lib/systemd/system/$unit" \
          "/etc/systemd/system/multi-user.target.wants/$unit" >>"$HW_LOG" 2>&1 &&
          hw_log "power-profiles-daemon: linked $unit" ||
          hw_log "WARNING: could not enable $unit"
      fi
    fi
  else
    hw_log "power-profiles-daemon: package not installed (skipped)"
  fi

  # thermald: Intel CPUs only, and only on bare metal.
  cpuinfo="$(cat "$cpuinfo_file" 2>/dev/null || true)"
  decision="$(hw_thermal_decision "$virt" "$cpuinfo")"
  if [[ "$decision" == "install" ]]; then
    unit=thermald.service
    if [[ -f "/usr/lib/systemd/system/$unit" ]]; then
      systemctl --root=/ enable "$unit" >>"$HW_LOG" 2>&1 || true
      if compgen -G "/etc/systemd/system/*.wants/$unit" >/dev/null; then
        hw_log "thermald: enabled $unit (Intel bare metal)"
      else
        mkdir -p /etc/systemd/system/multi-user.target.wants
        ln -sf "/usr/lib/systemd/system/$unit" \
          "/etc/systemd/system/multi-user.target.wants/$unit" >>"$HW_LOG" 2>&1 &&
          hw_log "thermald: linked $unit (Intel bare metal)" ||
          hw_log "WARNING: could not enable $unit"
      fi
    else
      hw_log "WARNING: thermald.service not installed; skipped"
    fi
  else
    hw_log "thermald: $decision"
  fi
}

# hw_apply_plan <logfile> <plan text from hw_plan>
hw_apply_plan() {
  local logfile="$1" plan="$2"
  local k v virt="" guest_pkgs="" gpus="" nvidia_gen="" nvidia_pkgs=""
  local nvidia_modules="" prime="" reason=""
  HW_LOG="$logfile"

  while IFS='=' read -r k v; do
    case "$k" in
      virt) virt="$v" ;;
      guest_pkgs) guest_pkgs="$v" ;;
      gpus) gpus="$v" ;;
      nvidia_gen) nvidia_gen="$v" ;;
      nvidia_pkgs) nvidia_pkgs="$v" ;;
      nvidia_modules) nvidia_modules="$v" ;;
      prime) prime="$v" ;;
      reason) reason="$v" ;;
    esac
  done <<<"$plan"

  hw_log "--- plan ---"
  hw_log "hypervisor: $virt"
  hw_log "GPU vendors: ${gpus:-none}"
  hw_log "guest tools: ${guest_pkgs:-none}"
  hw_log "NVIDIA generation: $nvidia_gen"
  hw_log "NVIDIA packages: ${nvidia_pkgs:-none}"
  hw_log "PRIME: $prime"
  hw_log "reason: $reason"

  hw_install_guest_tools "$virt"
  hw_install_nvidia "$nvidia_gen" "$nvidia_pkgs" "$nvidia_modules"
  hw_apply_performance "$virt" "${HW_CPUINFO:-/proc/cpuinfo}"
  return 0
}
