#!/usr/bin/env bash
# Unit tests for scripts/mahaos-setup (M5 part 3).
# Fake sudo/pacman/snapper/systemctl/usermod/makepkg/git in a temp PATH: nothing
# touches the real system. Checks the profile lists, the confirmation prompt,
# the order (snapshot before packages), the AI disk warning, the AUR warning and
# that the AUR build runs as a user build (no root), not through pacman -S.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TOOL="$ROOT/scripts/mahaos-setup"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0
ok()   { PASS=$((PASS + 1)); printf 'PASS %s\n' "$*"; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$*" >&2; }

BIN="$TMP/bin"
mkdir -p "$BIN"
LOG="$TMP/calls.log"
: >"$LOG"

cat >"$BIN/sudo" <<'EOF'
#!/usr/bin/env bash
printf 'sudo %s\n' "$*" >>"$MH_LOG"
exec "$@"
EOF
cat >"$BIN/snapper" <<'EOF'
#!/usr/bin/env bash
printf 'snapper %s\n' "$*" >>"$MH_LOG"
exit 0
EOF
cat >"$BIN/pacman" <<'EOF'
#!/usr/bin/env bash
printf 'pacman %s\n' "$*" >>"$MH_LOG"
exit 0
EOF
cat >"$BIN/systemctl" <<'EOF'
#!/usr/bin/env bash
printf 'systemctl %s\n' "$*" >>"$MH_LOG"
exit 0
EOF
cat >"$BIN/usermod" <<'EOF'
#!/usr/bin/env bash
printf 'usermod %s\n' "$*" >>"$MH_LOG"
exit 0
EOF
cat >"$BIN/mkinitcpio" <<'EOF'
#!/usr/bin/env bash
printf 'mkinitcpio %s\n' "$*" >>"$MH_LOG"
exit 0
EOF
cat >"$BIN/grub-mkconfig" <<'EOF'
#!/usr/bin/env bash
printf 'grub-mkconfig %s\n' "$*" >>"$MH_LOG"
exit 0
EOF
cat >"$BIN/git" <<'EOF'
#!/usr/bin/env bash
printf 'git %s\n' "$*" >>"$MH_LOG"
# fake clone: create target directory with a minimal PKGBUILD
if [[ "${1:-}" == "clone" ]]; then
  for last; do :; done
  mkdir -p "$last"
  printf 'pkgname=yay-bin\n' >"$last/PKGBUILD"
fi
exit 0
EOF
cat >"$BIN/makepkg" <<'EOF'
#!/usr/bin/env bash
printf 'makepkg %s (euid=%s)\n' "$*" "$(id -u)" >>"$MH_LOG"
if [[ $EUID -eq 0 ]]; then
  echo "refusing to run makepkg as root" >&2
  exit 1
fi
printf 'pkg' >"yay-bin-12.0.0-1-x86_64.pkg.tar.zst"
exit 0
EOF
chmod +x "$BIN"/*

CONF_MULTILIB="$TMP/pacman.conf"
printf '[options]\n[core]\n[extra]\n[multilib]\n' >"$CONF_MULTILIB"
CONF_NO_MULTILIB="$TMP/pacman-nomultilib.conf"
printf '[options]\n[core]\n[extra]\n' >"$CONF_NO_MULTILIB"

export MH_LOG="$LOG"
run() {
  : >"$LOG"
  PATH="$BIN:$PATH" MAHAOS_SETUP_PACMANCONF="$CONF_MULTILIB" \
    MAHAOS_SETUP_PACMAN_CONF="${TEST_CONF:-$CONF_MULTILIB}" \
    "$TOOL" "$@"
}

# 1. --list: every required profile and package is listed, no root needed.
out="$(run --list 2>&1)"
for profile in gaming dev virtualization ai zen-kernel aur-yay-bin; do
  grep -q "^$profile:" <<<"$out" && ok "--list has $profile" || fail "--list misses $profile"
done
for pkg in steam lutris gamemode mangohud wine docker podman git github-cli \
           python nodejs rustup jdk-openjdk qemu-full libvirt virt-manager \
           ollama linux-zen yay-bin; do
  grep -q "\b$pkg\b" <<<"$out" && ok "--list mentions $pkg" || fail "--list misses $pkg"
done
[[ ! -s "$LOG" ]] && ok "--list changes nothing" || fail "--list ran a command"

# 2. gaming: confirmation prompt "n" cancels before snapshot/pacman.
out="$(printf 'n\n' | run --profile gaming 2>&1)"
grep -q "Cancelled" <<<"$out" && ok "declining the prompt cancels" || fail "cancel message missing"
[[ ! -s "$LOG" ]] && ok "cancel takes no snapshot and installs nothing" || fail "cancel still ran commands: $(cat "$LOG")"

# 3. gaming --yes: snapshot BEFORE pacman -S, packages from Arch repos.
out="$(run --profile gaming --yes 2>&1)"; rc=$?
(( rc == 0 )) && ok "gaming --yes exits 0" || fail "gaming --yes exit $rc: $out"
snap_line="$(grep -n '^snapper ' "$LOG" | head -1 | cut -d: -f1)"
inst_line="$(grep -n '^pacman -S ' "$LOG" | head -1 | cut -d: -f1)"
[[ -n "$snap_line" && -n "$inst_line" && "$snap_line" -lt "$inst_line" ]] \
  && ok "gaming takes a snapper snapshot before installing" || fail "gaming snapshot order wrong: $(cat "$LOG")"
grep -q 'snapper .*profile: gaming' "$LOG" && ok "gaming snapshot label names the profile" || fail "gaming snapshot label wrong"
grep -q '^pacman -Sy --noconfirm' "$LOG" && ok "gaming syncs package databases" || fail "gaming did not sync db"
grep -q '^pacman -S --needed --noconfirm steam lutris gamemode' "$LOG" \
  && ok "gaming installs steam lutris gamemode from Arch repos" || fail "gaming package command wrong: $(cat "$LOG")"

# 4. dev: docker enabled and user added to the docker group.
out="$(run --profile dev --yes 2>&1)"; rc=$?
(( rc == 0 )) && ok "dev --yes exits 0" || fail "dev exit $rc"
grep -q '^systemctl enable --now docker.service' "$LOG" && ok "dev enables docker.service" || fail "dev did not enable docker"
grep -q '^usermod -aG docker ' "$LOG" && ok "dev adds the user to the docker group" || fail "dev did not add docker group"
grep -q '^pacman -S --needed --noconfirm docker docker-compose' "$LOG" && ok "dev installs docker/podman/git stack" || fail "dev package command wrong"

# 5. virtualization: libvirtd enabled, libvirt group, qemu/libvirt packages.
out="$(run --profile virtualization --yes 2>&1)"; rc=$?
(( rc == 0 )) && ok "virtualization --yes exits 0" || fail "virtualization exit $rc"
grep -q '^systemctl enable --now libvirtd.service' "$LOG" && ok "virtualization enables libvirtd" || fail "virtualization did not enable libvirtd"
grep -q '^usermod -aG libvirt ' "$LOG" && ok "virtualization adds the libvirt group" || fail "virtualization did not add libvirt group"
grep -q '^pacman -S --needed --noconfirm qemu-full libvirt virt-manager' "$LOG" && ok "virtualization installs qemu/libvirt/virt-manager" || fail "virtualization package command wrong"

# 6. ai: disk-space warning before any model download; runtime only.
out="$(run --profile ai --yes --dry-run 2>&1)"
grep -q 'DISK-SPACE WARNING' <<<"$out" && ok "ai prints the disk-space warning" || fail "ai warning missing"
grep -q 'models are NOT' <<<"$out" || grep -q 'Model weights are NOT' <<<"$out" \
  && ok "ai says model weights are not installed" || fail "ai model note missing"
[[ ! -s "$LOG" ]] && ok "ai --dry-run changes nothing" || fail "ai dry-run ran commands: $(cat "$LOG")"
out="$(run --profile ai --yes 2>&1)"; rc=$?
(( rc == 0 )) && ok "ai --yes exits 0" || fail "ai exit $rc"
grep -q '^pacman -S --needed --noconfirm ollama python-pip' "$LOG" && ok "ai installs only ollama/python-pip" || fail "ai package command wrong"
if grep -qE 'ollama pull .* >>|curl .*ollama' "$LOG"; then
  fail "ai downloaded a model during setup"
else
  ok "ai downloads no model during setup"
fi
grep -q '^systemctl enable --now ollama.service' "$LOG" && ok "ai enables ollama.service" || fail "ai did not enable ollama"

# 7. zen-kernel: packages + initramfs/GRUB regeneration after the snapshot.
out="$(run --profile zen-kernel --yes 2>&1)"; rc=$?
(( rc == 0 )) && ok "zen-kernel --yes exits 0" || fail "zen-kernel exit $rc"
grep -q '^pacman -S --needed --noconfirm linux-zen linux-zen-headers' "$LOG" && ok "zen-kernel installs linux-zen" || fail "zen-kernel package command wrong"
grep -q '^mkinitcpio -P' "$LOG" && ok "zen-kernel regenerates the initramfs" || fail "zen-kernel mkinitcpio missing"
grep -q '^grub-mkconfig -o /boot/grub/grub.cfg' "$LOG" && ok "zen-kernel regenerates GRUB" || fail "zen-kernel grub-mkconfig missing"

# 8. gaming without [multilib] fails before any change (not dry-run).
TEST_CONF="$CONF_NO_MULTILIB" out="$(TEST_CONF="$CONF_NO_MULTILIB" run --profile gaming --yes 2>&1)"; rc=$?
(( rc != 0 )) && ok "gaming without multilib fails" || fail "gaming without multilib should fail"
grep -q 'multilib' <<<"$out" && ok "error explains the missing multilib" || fail "multilib error missing: $out"
[[ ! -s "$LOG" ]] && ok "multilib failure changes nothing" || fail "multilib failure ran commands: $(cat "$LOG")"

# 9. aur-yay-bin: warning, user build (never root), not pacman -S.
out="$(run --profile aur-yay-bin --yes --dry-run 2>&1)"
grep -q 'AUR PACKAGES ARE UNREVIEWED' <<<"$out" && ok "aur profile prints the unreviewed warning" || fail "aur warning missing"
grep -q 'never as root' <<<"$out" && ok "aur profile says never as root" || fail "aur root note missing"
out="$({ PATH="$BIN:$PATH" MAHAOS_SETUP_PACMAN_CONF="$CONF_MULTILIB" MH_LOG="$LOG" "$TOOL" --profile aur-yay-bin --yes 2>&1; })"
rc=$?
grep -q 'WARNING: AUR PACKAGES ARE UNREVIEWED' <<<"$out" && ok "aur real run prints the warning" || fail "aur real run warning missing"
(( rc == 0 )) && ok "aur run in the fake env exits 0" || fail "aur fake run exit $rc: $out"
grep -q 'snapper .*profile: aur-yay-bin' "$LOG" && ok "aur takes a snapshot first" || fail "aur snapshot missing: $(cat "$LOG")"
grep -q '^git clone --depth 1 .*yay-bin\.git' "$LOG" && ok "aur clones yay-bin from the AUR" || fail "aur clone missing"
grep -q '^makepkg --noconfirm (euid=' "$LOG" && ! grep -q 'makepkg .*euid=0' "$LOG" \
  && ok "aur builds yay-bin with makepkg as a normal user, never root" \
  || fail "aur makepkg root/not run wrong: $(cat "$LOG")"
grep -q '^pacman -U --noconfirm .*yay-bin-.*\.pkg\.tar\.zst' "$LOG" \
  && ok "aur installs the locally built yay-bin package" || fail "aur pacman -U missing: $(cat "$LOG")"
if grep -q '^pacman -S .*yay-bin' "$LOG"; then
  fail "aur profile tried to install yay-bin with pacman -S"
else
  ok "aur profile does not use pacman -S for yay-bin"
fi

# 10. dry-run changes nothing.
out="$(run --profile dev --yes --dry-run 2>&1)"
grep -q '\[dry-run\]' <<<"$out" && ok "dry-run prints the commands" || fail "dry-run output missing"
[[ ! -s "$LOG" ]] && ok "dry-run executes nothing" || fail "dry-run ran commands: $(cat "$LOG")"

# 11. unknown profile fails with a clear error.
out="$(run --profile nope 2>&1)"; rc=$?
(( rc != 0 )) && ok "unknown profile exits nonzero" || fail "unknown profile should fail"
grep -q 'unknown profile: nope' <<<"$out" && ok "unknown profile error is clear" || fail "unknown profile error missing"

printf '\nMAHAOS-SETUP UNIT: %d passed, %d failed\n' "$PASS" "$FAIL"
(( FAIL == 0 ))
