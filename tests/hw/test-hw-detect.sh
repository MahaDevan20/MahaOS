#!/usr/bin/env bash
# Unit tests for the M5 hardware detection logic. Pure functions only: fake
# `lspci -nn` text and fake systemd-detect-virt values, no VM and no root.
#
#   bash tests/hw/test-hw-detect.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=configs/hardware/hw-detect.sh
source "$ROOT/configs/hardware/hw-detect.sh"

pass=0
fail=0
check() {
  local name="$1" expected="$2" actual="$3"
  if [[ "$actual" == "$expected" ]]; then
    echo "ok: $name"
    pass=$((pass + 1))
  else
    echo "FAIL: $name: expected '$expected', got '$actual'"
    fail=$((fail + 1))
  fi
}

plan_field() {
  local text="$1" virt="$2" key="$3"
  hw_plan "$text" "$virt" | awk -F= -v k="$key" '$1 == k { sub(/^[^=]*=/, ""); print }'
}

# --- Hypervisor detection ---------------------------------------------------
QEMU_PCI="00:01.0 VGA compatible controller [0300]: Red Hat, Inc. Virtio 1.0 GPU [1af4:1050] (rev 01)"
VBOX_PCI="00:02.0 VGA compatible controller [0300]: VMware SVGA II Adapter [80ee:beef]"
VMWARE_PCI="00:0f.0 VGA compatible controller [0300]: VMware SVGA II Adapter [15ad:0405]"
HYPERV_PCI="00:08.0 VGA compatible controller [0300]: Microsoft Corporation Hyper-V virtual VGA [1414:5353]"
check "systemd-detect-virt qemu -> qemu" "qemu" "$(hw_virt_kind "$QEMU_PCI" kvm)"
check "lspci fallback virtio -> qemu" "qemu" "$(hw_virt_kind "$QEMU_PCI" none)"
check "lspci fallback 80ee -> virtualbox" "virtualbox" "$(hw_virt_kind "$VBOX_PCI" none)"
check "lspci fallback 15ad -> vmware" "vmware" "$(hw_virt_kind "$VMWARE_PCI" none)"
check "lspci fallback 1414 -> hyperv" "hyperv" "$(hw_virt_kind "$HYPERV_PCI" none)"
check "bare metal -> none" "none" "$(hw_virt_kind "01:00.0 VGA compatible controller [0300]: Advanced Micro Devices [1002:1638]" none)"
check "qemu guest tools" "qemu-guest-agent spice-vdagent" "$(plan_field "$QEMU_PCI" kvm guest_pkgs)"
check "virtualbox guest tools" "virtualbox-guest-utils xorg-xrandr" "$(plan_field "$VBOX_PCI" oracle guest_pkgs)"
check "vmware guest tools" "libdnet libmspack libsigc++ libxss lsb-release uriparser xmlsec open-vm-tools" "$(plan_field "$VMWARE_PCI" vmware guest_pkgs)"
check "hyperv needs no guest tool package" "" "$(plan_field "$HYPERV_PCI" microsoft guest_pkgs)"

# --- GPU detection ----------------------------------------------------------
AMD_ONLY="03:00.0 VGA compatible controller [0300]: Advanced Micro Devices, Inc. [AMD/ATI] Navi 24 [Radeon RX 6400/6500 XT/6500M] [1002:743f] (rev c7)"
INTEL_ONLY="00:02.0 VGA compatible controller [0300]: Intel Corporation Alder Lake-P Integrated Graphics Controller [8086:46a6] (rev 0c)"
NVIDIA_TURING="01:00.0 VGA compatible controller [0300]: NVIDIA Corporation TU116 [GeForce GTX 1660 SUPER] [10de:21c4] (rev a1)"
NVIDIA_AMPERE="01:00.0 VGA compatible controller [0300]: NVIDIA Corporation GA106 [GeForce RTX 3060 Lite Hash Rate] [10de:2504] (rev a1)"
NVIDIA_ADA="01:00.0 VGA compatible controller [0300]: NVIDIA Corporation AD107 [GeForce RTX 4060] [10de:2882] (rev a1)"
NVIDIA_G_MAXWELL="01:00.0 VGA compatible controller [0300]: NVIDIA Corporation GM204 [GeForce GTX 970] [10de:13c2] (rev a1)"
NVIDIA_G_PASCAL="01:00.0 VGA compatible controller [0300]: NVIDIA Corporation GP107 [GeForce GTX 1050 Ti] [10de:1c82] (rev a1)"
NVIDIA_QUADRO="01:00.0 VGA compatible controller [0300]: NVIDIA Corporation GK107GLM [Quadro K1100M] [10de:0ff6] (rev a1)"
NVIDIA_UNKNOWN="01:00.0 VGA compatible controller [0300]: NVIDIA Corporation Device [10de:2999] (rev a1)"
NVIDIA_HYBRID="00:02.0 VGA compatible controller [0300]: Intel Corporation Alder Lake-P Integrated Graphics Controller [8086:46a6] (rev 0c)
01:00.0 3D controller [0302]: NVIDIA Corporation GA107M [GeForce RTX 3050 Mobile] [10de:25a2] (rev a1)"
NVIDIA_TURING_HYBRID="00:02.0 VGA compatible controller [0300]: Intel Corporation Alder Lake-P Integrated Graphics Controller [8086:46a6] (rev 0c)
01:00.0 3D controller [0302]: NVIDIA Corporation TU117M [GeForce GTX 1650 Mobile / Max-Q] [10de:1f91] (rev a1)"
AMD_INTEL_HYBRID="03:00.0 VGA compatible controller [0300]: Advanced Micro Devices, Inc. [AMD/ATI] Navi 24 [Radeon RX 6500M] [1002:743f] (rev c7)
00:02.0 VGA compatible controller [0300]: Intel Corporation Alder Lake-P Integrated Graphics Controller [8086:46a6] (rev 0c)"

check "AMD alone -> no extra packages" "" "$(plan_field "$AMD_ONLY" none nvidia_pkgs)"
check "Intel alone -> no extra packages" "" "$(plan_field "$INTEL_ONLY" none nvidia_pkgs)"
check "AMD+Intel hybrid -> no NVIDIA packages" "" "$(plan_field "$AMD_INTEL_HYBRID" none nvidia_pkgs)"
check "AMD+Intel hybrid -> prime=no" "no" "$(plan_field "$AMD_INTEL_HYBRID" none prime)"

check "Turing TU116 -> turing_plus" "turing_plus" "$(plan_field "$NVIDIA_TURING" none nvidia_gen)"
check "Ampere GA106 -> turing_plus" "turing_plus" "$(plan_field "$NVIDIA_AMPERE" none nvidia_gen)"
check "Ada AD107 -> turing_plus" "turing_plus" "$(plan_field "$NVIDIA_ADA" none nvidia_gen)"
check "Maxwell GM204 -> legacy" "legacy" "$(plan_field "$NVIDIA_G_MAXWELL" none nvidia_gen)"
check "Pascal GP107 -> legacy" "legacy" "$(plan_field "$NVIDIA_G_PASCAL" none nvidia_gen)"
check "Kepler Quadro GK107 -> legacy" "legacy" "$(plan_field "$NVIDIA_QUADRO" none nvidia_gen)"
check "unknown NVIDIA id -> legacy (no auto driver)" "legacy" "$(plan_field "$NVIDIA_UNKNOWN" none nvidia_gen)"

check "Turing gets nvidia-open for both kernels" \
  "egl-wayland egl-wayland2 egl-gbm egl-x11 eglexternalplatform nvidia-utils nvidia-open nvidia-open-lts" \
  "$(plan_field "$NVIDIA_TURING" none nvidia_pkgs)"
check "Turing sets initramfs modules" "yes" "$(plan_field "$NVIDIA_TURING" none nvidia_modules)"
check "Turing desktop is not hybrid -> prime=no" "no" "$(plan_field "$NVIDIA_TURING" none prime)"
check "Turing hybrid (Intel+NVIDIA) -> prime=yes" "yes" "$(plan_field "$NVIDIA_TURING_HYBRID" none prime)"
check "Turing hybrid adds nvidia-prime" "yes" \
  "$(plan_field "$NVIDIA_TURING_HYBRID" none nvidia_pkgs | grep -qw nvidia-prime && echo yes || echo no)"
check "Ampere hybrid adds nvidia-prime" "yes" \
  "$(plan_field "$NVIDIA_HYBRID" none nvidia_pkgs | grep -qw nvidia-prime && echo yes || echo no)"
check "Ampere hybrid has both vendors" "intel nvidia" "$(plan_field "$NVIDIA_HYBRID" none gpus)"
check "Maxwell installs no driver package" "" "$(plan_field "$NVIDIA_G_MAXWELL" none nvidia_pkgs)"
check "Maxwell sets no nvidia modules" "no" "$(plan_field "$NVIDIA_G_MAXWELL" none nvidia_modules)"
check "Maxwell prime=no" "no" "$(plan_field "$NVIDIA_G_MAXWELL" none prime)"
check "Turing has no legacy packages in its list" \
  "no" "$(plan_field "$NVIDIA_TURING" none nvidia_pkgs | grep -qE 'nvidia-(470|390|340|580)' && echo yes || echo no)"

# --- Plan parsing is safe: no eval, values are plain tokens ------------------
plan="$(hw_plan "$NVIDIA_HYBRID" kvm)"
check "plan has exactly 8 keys" "8" "$(grep -c . <<<"$plan")"
check "plan keys are expected" "virt guest_pkgs gpus nvidia_gen nvidia_pkgs nvidia_modules prime reason" \
  "$(awk -F= '{printf "%s%s", sep, $1; sep=" "}' <<<"$plan")"

# --- CPU vendor and thermald decision (M5 part 4) ---------------------------
INTEL_CPU=$'vendor_id\t: GenuineIntel\nmodel name\t: Intel(R) Core(TM) i7-11800H'
AMD_CPU=$'vendor_id\t: AuthenticAMD\nmodel name\t: AMD Ryzen 7 5800X'
OTHER_CPU=$'CPU family\t: 1\nmodel name\t: Some CPU'
check "cpu vendor intel" "intel" "$(hw_cpu_vendor "$INTEL_CPU")"
check "cpu vendor amd" "amd" "$(hw_cpu_vendor "$AMD_CPU")"
check "cpu vendor other" "other" "$(hw_cpu_vendor "$OTHER_CPU")"
check "cpu vendor unknown (empty)" "unknown" "$(hw_cpu_vendor "")"
check "thermald on Intel bare metal" "install" "$(hw_thermal_decision none "$INTEL_CPU")"
check "thermald skipped on AMD bare metal" "skip:" "$(hw_thermal_decision none "$AMD_CPU" | cut -c1-5)"
check "thermald skipped in a VM with Intel host CPU" "skip:" "$(hw_thermal_decision qemu "$INTEL_CPU" | cut -c1-5)"
echo "thermald AMD reason: $(hw_thermal_decision none "$AMD_CPU")"
echo "thermald QEMU reason: $(hw_thermal_decision qemu "$INTEL_CPU")"

echo
echo "HW DETECT UNIT: $pass passed, $fail failed"
(( fail == 0 ))
