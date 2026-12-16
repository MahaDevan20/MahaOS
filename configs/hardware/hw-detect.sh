#!/usr/bin/env bash
# MahaOS hardware detection library (M5).
#
# Sourced by installer/postinstall/50-hardware-detect.sh (install time) and by
# /usr/bin/mahaos-first-boot (first boot of the installed system). The pure
# classification functions take text as arguments so tests/hw/test-hw-detect.sh
# can feed fake `lspci -nn` output and fake hypervisor names without a VM.
#
# Nothing here installs packages; the callers do that from /opt/mahaos-offline.
# shellcheck shell=bash

# hw_virt_kind <lspci -nn text> [systemd-detect-virt value]
# Prints: qemu | virtualbox | vmware | hyperv | none
hw_virt_kind() {
  local text="${1:-}" virt="${2:-none}"
  case "$virt" in
    qemu|kvm)      printf 'qemu\n'; return 0 ;;
    oracle)        printf 'virtualbox\n'; return 0 ;;
    vmware)        printf 'vmware\n'; return 0 ;;
    microsoft)     printf 'hyperv\n'; return 0 ;;
  esac
  # Fallback when systemd-detect-virt is unavailable: PCI vendor IDs of the
  # virtual devices every one of these hypervisors exposes.
  if grep -qE '\[1af4:[0-9a-fA-F]{4}\]' <<<"$text"; then
    printf 'qemu\n'
  elif grep -qE '\[80ee:[0-9a-fA-F]{4}\]' <<<"$text"; then
    printf 'virtualbox\n'
  elif grep -qE '\[15ad:[0-9a-fA-F]{4}\]' <<<"$text"; then
    printf 'vmware\n'
  elif grep -qE '\[1414:[0-9a-fA-F]{4}\]' <<<"$text"; then
    printf 'hyperv\n'
  else
    printf 'none\n'
  fi
}

# hw_guest_packages <virt kind>
# Prints the offline packages that belong to the hypervisor's guest tools.
hw_guest_packages() {
  case "${1:-none}" in
    qemu)       printf 'qemu-guest-agent spice-vdagent\n' ;;
    virtualbox) printf 'virtualbox-guest-utils xorg-xrandr\n' ;;
    vmware)
      # libdnet/libmspack/libsigc++/libxss/lsb-release/uriparser/xmlsec are
      # open-vm-tools' dependencies that are not already on the ISO.
      printf 'libdnet libmspack libsigc++ libxss lsb-release uriparser xmlsec open-vm-tools\n'
      ;;
    hyperv|none) : ;;
  esac
}

# hw_gpu_entries <lspci -nn text>
# Prints one line per GPU: "<vendor>:<device id>:<full lspci line>"
# vendor is nvidia, amd or intel.
hw_gpu_entries() {
  local text="${1:-}" line
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    [[ "$line" =~ (VGA\ compatible\ controller|3D\ controller|Display\ controller) ]] || continue
    if [[ "$line" =~ \[10de:([0-9a-fA-F]{4})\] ]]; then
      printf 'nvidia:%s:%s\n' "${BASH_REMATCH[1],,}" "$line"
    elif [[ "$line" =~ \[1002:([0-9a-fA-F]{4})\] ]]; then
      printf 'amd:%s:%s\n' "${BASH_REMATCH[1],,}" "$line"
    elif [[ "$line" =~ \[8086:([0-9a-fA-F]{4})\] ]]; then
      printf 'intel:%s:%s\n' "${BASH_REMATCH[1],,}" "$line"
    fi
  done <<<"$text"
}

# hw_nvidia_generation <full lspci line>
# Prints: turing_plus | legacy | unknown
# nvidia-open supports Turing (TU) and newer: Ampere (GA), Hopper (GH),
# Ada (AD), Blackwell (GB). Older cards use the legacy branches, which are
# AUR-only on Arch (verified 2026-12-15); they keep nouveau instead.
hw_nvidia_generation() {
  local line="${1:-}"
  if [[ "$line" =~ (^|[^A-Za-z])(TU[0-9][0-9][0-9]|GA[0-9][0-9][0-9]|GH[0-9][0-9][0-9]|AD[0-9][0-9][0-9]|GB[0-9][0-9][0-9])([^0-9]|$) ]] ||
     [[ "$line" =~ (RTX\ 20|RTX\ 30|RTX\ 40|RTX\ 50|GTX\ 16|Tesla\ T4|A100|H100|L40) ]]; then
    printf 'turing_plus\n'
  elif [[ "$line" =~ (^|[^A-Za-z])(GV[0-9][0-9][0-9]|GP[0-9][0-9][0-9]|GM[0-9][0-9][0-9]|GK[0-9][0-9][0-9]|GF[0-9][0-9][0-9])([^0-9]|$) ]] ||
       [[ "$line" =~ (GeForce\ GTX\ (6|7|9|10)[0-9][0-9]|GeForce\ GT\ |Quadro\ [KMP]) ]]; then
    printf 'legacy\n'
  else
    printf 'unknown\n'
  fi
}

# hw_plan <lspci -nn text> [systemd-detect-virt value]
# Pure decision function. Prints key=value lines:
#   virt=<kind>
#   guest_pkgs=<space separated>
#   gpus=<space separated vendors, e.g. "intel nvidia">
#   nvidia_gen=<turing_plus|legacy|unknown|none>
#   nvidia_pkgs=<space separated offline packages>
#   nvidia_modules=<yes|no>
#   prime=<yes|no>
#   reason=<one line why the NVIDIA decision was made>
hw_plan() {
  local text="${1:-}" virt_arg="${2:-none}"
  local virt entries vendors="" nvidia_gen="none" nvidia_pkgs="" nvidia_modules="no"
  local prime="no" reason="no NVIDIA GPU detected" vendor desc gen have_legacy=0 have_modern=0
  local guest_pkgs

  virt="$(hw_virt_kind "$text" "$virt_arg")"
  guest_pkgs="$(hw_guest_packages "$virt")"

  entries="$(hw_gpu_entries "$text")"
  if [[ -n "$entries" ]]; then
    while IFS= read -r line; do
      [[ -n "$line" ]] || continue
      vendor="${line%%:*}"
      case " $vendors " in
        *" $vendor "*) ;;
        *) vendors="${vendors:+$vendors }$vendor" ;;
      esac
    done <<<"$entries"
  fi

  if grep -q '^nvidia:' <<<"$entries"; then
    while IFS= read -r line; do
      [[ "$line" == nvidia:* ]] || continue
      desc="${line#nvidia:*:}"
      gen="$(hw_nvidia_generation "$desc")"
      case "$gen" in
        turing_plus) have_modern=1 ;;
        legacy|unknown) have_legacy=1 ;;
      esac
    done <<<"$entries"

    if (( have_modern && ! have_legacy )); then
      nvidia_gen="turing_plus"
      # Both kernels ship with the ISO: nvidia-open matches the stock linux
      # kernel, nvidia-open-lts the fallback kernel. Same driver branch, two
      # kernel modules; they own different files and do not conflict.
      nvidia_pkgs="egl-wayland egl-wayland2 egl-gbm egl-x11 eglexternalplatform nvidia-utils nvidia-open nvidia-open-lts"
      nvidia_modules="yes"
      if [[ " $vendors " == *" intel "* || " $vendors " == *" amd "* ]]; then
        prime="yes"
        nvidia_pkgs="$nvidia_pkgs nvidia-prime"
        reason="NVIDIA Turing or newer on a hybrid system: installing nvidia-open for both kernels and PRIME offload (nvidia-prime)"
      else
        reason="NVIDIA Turing or newer: installing nvidia-open for both kernels"
      fi
    else
      nvidia_gen="legacy"
      reason="NVIDIA GPU older than Turing (or unknown generation): Arch has no legacy NVIDIA package in its repositories (legacy branches are AUR-only), so nouveau stays in use and no proprietary driver is installed"
    fi
  fi

  printf 'virt=%s\n' "$virt"
  printf 'guest_pkgs=%s\n' "$guest_pkgs"
  printf 'gpus=%s\n' "$vendors"
  printf 'nvidia_gen=%s\n' "$nvidia_gen"
  printf 'nvidia_pkgs=%s\n' "$nvidia_pkgs"
  printf 'nvidia_modules=%s\n' "$nvidia_modules"
  printf 'prime=%s\n' "$prime"
  printf 'reason=%s\n' "$reason"
}

# hw_cpu_vendor <cpuinfo text>
# Prints: intel | amd | other | unknown
hw_cpu_vendor() {
  local text="${1:-}"
  if grep -qiE '^vendor_id[[:space:]]*:[[:space:]]*GenuineIntel' <<<"$text"; then
    printf 'intel\n'
  elif grep -qiE '^vendor_id[[:space:]]*:[[:space:]]*AuthenticAMD' <<<"$text"; then
    printf 'amd\n'
  elif grep -q . <<<"$text"; then
    printf 'other\n'
  else
    printf 'unknown\n'
  fi
}

# hw_thermal_decision <virt kind> <cpuinfo text>
# thermald is Intel-only and pointless in a virtual machine. Prints "install"
# when thermald.service should be enabled, otherwise "skip: <reason>".
hw_thermal_decision() {
  local virt="${1:-none}" cpuinfo="${2:-}" vendor
  if [[ "$virt" != "none" ]]; then
    printf 'skip: virtual machine (%s), thermald is for Intel bare metal\n' "$virt"
    return 0
  fi
  vendor="$(hw_cpu_vendor "$cpuinfo")"
  if [[ "$vendor" == "intel" ]]; then
    printf 'install\n'
  else
    printf 'skip: CPU vendor %s is not Intel\n' "$vendor"
  fi
}
