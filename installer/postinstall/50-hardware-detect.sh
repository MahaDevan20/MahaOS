#!/usr/bin/env bash
# Runs inside the target chroot during install (M5).
#
# Detects the GPU(s) and hypervisor, installs matching guest tools and (for
# NVIDIA Turing or newer) the nvidia-open driver from the offline repository on
# the ISO (/opt/mahaos-offline), and enables the first-boot service that repeats
# this detection on the real machine. AMD and Intel need nothing extra (mesa and
# vulkan drivers are already installed). Never fails the installation: a wrong
# guess must not cost the user a working system.
set -euo pipefail

export LC_ALL=C

LOG_DIR=/var/log/mahaos
mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/hardware.log"

{
  echo "=== MahaOS hardware detection (install): $(date -u +%FT%TZ) ==="
  echo "--- VGA/3D controllers ---"
  lspci -nnk 2>/dev/null | grep -A3 -Ei 'vga|3d controller|display controller' || true
  echo "--- Hypervisor ---"
  systemd-detect-virt 2>/dev/null || echo none
  echo "--- CPU ---"
  grep -m1 'model name' /proc/cpuinfo || true
} >>"$LOG"

# Detection library and apply helper are shipped by mahaos-settings.
# shellcheck source=configs/hardware/hw-detect.sh
source /usr/share/mahaos/hw-detect.sh
# shellcheck source=configs/hardware/hw-apply.sh
source /usr/share/mahaos/hw-apply.sh

lspci_text="$(lspci -nn 2>/dev/null || true)"
virt_raw="$(systemd-detect-virt 2>/dev/null || echo none)"
plan="$(hw_plan "$lspci_text" "$virt_raw")"
if [[ -n "$plan" ]]; then
  hw_apply_plan "$LOG" "$plan" || echo "WARNING: hardware plan apply returned an error" >>"$LOG"
else
  echo "WARNING: hardware detection produced no plan" >>"$LOG"
fi

# The first-boot service repeats detection on the installed machine (real
# hardware, after the ISO is gone) and marks itself done.
if [[ -f /usr/lib/systemd/system/mahaos-first-boot.service ]]; then
  if systemctl --root=/ enable mahaos-first-boot.service >>"$LOG" 2>&1; then
    echo ":: [mahaos] enabled mahaos-first-boot.service" >>"$LOG"
  else
    echo ":: [mahaos] WARNING: could not enable mahaos-first-boot.service" >>"$LOG"
  fi
else
  echo ":: [mahaos] ERROR: mahaos-first-boot.service is not installed" >>"$LOG"
fi

# Firewall defaults: deny incoming, allow outgoing, nothing else.
if command -v ufw >/dev/null 2>&1; then
  sed -i 's/^ENABLED=.*/ENABLED=yes/' /etc/ufw/ufw.conf 2>/dev/null || true
  sed -i 's/^DEFAULT_INPUT_POLICY=.*/DEFAULT_INPUT_POLICY="DROP"/' /etc/default/ufw 2>/dev/null || true
  sed -i 's/^DEFAULT_OUTPUT_POLICY=.*/DEFAULT_OUTPUT_POLICY="ACCEPT"/' /etc/default/ufw 2>/dev/null || true
fi

echo ":: [mahaos] hardware detection finished, see $LOG"
