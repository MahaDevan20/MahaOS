#!/usr/bin/env bash
# Build repo/offline/: a small local pacman repository shipped on the ISO at
# /opt/mahaos-offline/. It holds the packages the offline hardware detection
# installs during install/first boot:
#   * guest tools for QEMU/KVM, VirtualBox and VMware
#   * the NVIDIA open kernel modules (Turing and newer), nvidia-utils and the
#     EGL/Wayland libraries they need, all from the pinned Arch Linux Archive
#     date so they match the ISO's linux 7.2.11 and linux-lts 6.18.60 kernels.
#
# Rules (blueprint §2 #16, §6):
#   * Every package is an official Arch package from the same pinned archive
#     date as the ISO. Nothing comes from the AUR or a third-party repo.
#   * Each download is checked against the SHA-256 recorded in the archive's
#     signed package database; a mismatch aborts the build.
#   * Legacy NVIDIA branches (580xx/470xx/390xx) are AUR-only on Arch (verified
#     2026-12-15). They are not downloaded here; older GPUs keep nouveau.
#
# Usage: scripts/build-offline-repo.sh [--force] [--guest-only]
set -euo pipefail

# shellcheck source=scripts/lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

require curl sha256sum bsdtar repo-add

OFFLINE_DIR="$REPO_DIR/offline"
PINNED="$(pinned_date)"
ARCHIVE_BASE="https://archive.archlinux.org/repos/${PINNED}"

# Packages to resolve from the pinned Arch extra repository. Dependencies that
# are already inside the ISO's package list are listed explicitly below as the
# needed offline closure (computed against the ISO manifest); the repo contains
# exactly these files so it stays small.
GUEST_PKGS=(
  # Guest tools (M5 part 1)
  qemu-guest-agent spice-vdagent
  virtualbox-guest-utils xorg-xrandr
  open-vm-tools libdnet libmspack 'libsigc++' libxss lsb-release uriparser xmlsec
)
NVIDIA_PKGS=(
  # NVIDIA open driver (M5 part 2)
  nvidia-open nvidia-open-lts nvidia-utils nvidia-prime
  egl-wayland egl-wayland2 egl-gbm egl-x11 eglexternalplatform
)

force=0
guest_only=0
for arg in "$@"; do
  case "$arg" in
    --force) force=1 ;;
    --guest-only) guest_only=1 ;;
    *) die "unknown argument: $arg" ;;
  esac
done
if (( guest_only )); then
  OFFLINE_PKGS=("${GUEST_PKGS[@]}")
else
  OFFLINE_PKGS=("${GUEST_PKGS[@]}" "${NVIDIA_PKGS[@]}")
fi

mkdir -p "$OFFLINE_DIR"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

download_file() {
  # download_file <url> <dest>
  # archive.archlinux.org throttles one long connection, while short range
  # requests run at full speed -- fetch anything over 1 MiB in parallel ranges.
  local url="$1" out="$2" len chunk count parts i start end part pid ok
  local -a pids
  len="$(curl -fsSI --max-time 60 "$url" |
    awk 'tolower($1) == "content-length:" { print $2 }' | tr -d '\r' | tail -1)"
  if [[ "$len" =~ ^[0-9]+$ && "$len" -gt 1048576 ]]; then
    # 4 MiB ranges: even a slow connection finishes one range well inside
    # the 300 s limit (a 20 MiB range could time out on a throttled link).
    chunk=$((4 * 1024 * 1024))
    count=$(( (len + chunk - 1) / chunk ))
    parts="$TMP/dl.$$.$RANDOM"
    rm -rf "$parts"
    mkdir -p "$parts"
    pids=()
    ok=0
    for ((i = 0; i < count; i++)); do
      start=$(( i * chunk ))
      end=$(( start + chunk - 1 ))
      if (( end >= len )); then
        end=$(( len - 1 ))
      fi
      part="$parts/$(printf '%04d' "$i")"
      (
        for attempt in 1 2 3 4 5 6; do
          if curl -fsSL --max-time 300 -r "$start-$end" -o "$part.tmp" "$url"; then
            mv "$part.tmp" "$part"
            exit 0
          fi
          sleep 2
        done
        exit 1
      ) &
      pids+=($!)
      if (( ${#pids[@]} >= 8 )); then
        wait "${pids[0]}" || { ok=1; break; }
        pids=("${pids[@]:1}")
      fi
    done
    if (( ! ok )); then
      for pid in "${pids[@]}"; do wait "$pid" || ok=1; done
    fi
    if (( ! ok )); then
      cat "$parts"/* >"$out"
    fi
    rm -rf "$parts"
    (( ! ok ))
    return
  fi
  local attempt
  for attempt in 1 2 3 4 5 6 7 8; do
    if curl -fsSL -C - --retry 3 --retry-delay 2 --max-time 1800 \
         -o "$out" "$url"; then
      return 0
    fi
    log "download attempt $attempt failed for $(basename "$url"); resuming"
    sleep 3
  done
  return 1
}

log "pinned Arch archive date: $PINNED"
log "resolving package metadata from the archive databases"
DB_CACHE="$PROJECT_ROOT/build/cache/arch-${PINNED//\//-}"
mkdir -p "$DB_CACHE"
for db in extra core; do
  if [[ -s "$DB_CACHE/$db.db.tar.gz" ]]; then
    log "using cached $db.db.tar.gz ($DB_CACHE)"
    cp "$DB_CACHE/$db.db.tar.gz" "$TMP/$db.db.tar.gz"
  else
    rm -f "$TMP/$db.db.tar.gz"
    download_file "$ARCHIVE_BASE/$db/os/x86_64/$db.db.tar.gz" \
      "$TMP/$db.db.tar.gz" || die "failed to download $db.db"
    cp "$TMP/$db.db.tar.gz" "$DB_CACHE/$db.db.tar.gz"
  fi
done

mkdir -p "$TMP/db/extra" "$TMP/db/core"
bsdtar -xf "$TMP/extra.db.tar.gz" -C "$TMP/db/extra"
bsdtar -xf "$TMP/core.db.tar.gz" -C "$TMP/db/core"

db_field() {
  # db_field <db> <pkg> <field>  (FIELD without % signs)
  local db="$1" pkg="$2" field="$3" dir name
  shopt -s nullglob
  for dir in "$TMP/db/$db/${pkg}"-[0-9]*; do
    [[ -d "$dir" ]] || continue
    name="$(awk '$0 == "%NAME%" { getline; print; exit }' "$dir/desc")"
    [[ "$name" == "$pkg" ]] || continue
    shopt -u nullglob
    awk -v f="%${field}%" '$0 == f { getline; print; exit }' "$dir/desc"
    return 0
  done
  shopt -u nullglob
  return 0
}

manifest="$OFFLINE_DIR/OFFLINE_MANIFEST.txt"
{
  echo "# MahaOS offline repository packages (Arch archive $PINNED)"
  echo "# <name> <version> <filename> <sha256>"
} >"$manifest"

missing=()
selected_files=()
for pkg in "${OFFLINE_PKGS[@]}"; do
  repo="extra"
  filename="$(db_field "$repo" "$pkg" FILENAME)"
  if [[ -z "$filename" ]]; then
    repo="core"
    filename="$(db_field "$repo" "$pkg" FILENAME)"
  fi
  if [[ -z "$filename" ]]; then
    missing+=("$pkg")
    continue
  fi
  version="$(db_field "$repo" "$pkg" VERSION)"
  sha="$(db_field "$repo" "$pkg" SHA256SUM)"
  dest="$OFFLINE_DIR/$filename"

  if (( ! force )) && [[ -f "$dest" ]] &&
     [[ "$(sha256sum "$dest" | awk '{print $1}')" == "$sha" ]]; then
    log "$pkg $version already present"
  else
    log "downloading $pkg $version from $repo"
    rm -f "$dest" "$dest.part"
    url="$ARCHIVE_BASE/$repo/os/x86_64/$filename"
    download_file "$url" "$dest.part" || die "download failed: $pkg ($filename)"
    actual="$(sha256sum "$dest.part" | awk '{print $1}')"
    if [[ "$actual" != "$sha" ]]; then
      rm -f "$dest.part"
      die "SHA-256 mismatch for $pkg: expected $sha, got $actual"
    fi
    mv "$dest.part" "$dest"
  fi
  printf '%s %s %s %s\n' "$pkg" "$version" "$filename" "$sha" >>"$manifest"
  selected_files+=("$dest")
done

if (( ${#missing[@]} )); then
  die "packages not found in the pinned Arch archive: ${missing[*]}"
fi

# Always rebuild the repository database from the selected package files only,
# so a package cached from another mode (for example NVIDIA in --guest-only) is
# not listed in the database used for this ISO.
log "rebuilding the offline repository database"
rm -f "$OFFLINE_DIR"/mahaos-offline.db* "$OFFLINE_DIR"/mahaos-offline.files*
repo-add --remove --quiet "$OFFLINE_DIR/mahaos-offline.db.tar.gz" \
  "${selected_files[@]}"


# The two NVIDIA module packages must not own the same files, or installing
# both for the two kernels would be a file conflict. Assert it when NVIDIA is
# part of this repository.
if (( ! guest_only )); then
  # Compare real payload files only: package metadata (.PKGINFO, .MTREE,
  # .BUILDINFO) and directory entries are owned by every package.
  conflicts="$(
    {
      bsdtar -tf "$OFFLINE_DIR"/nvidia-open-[0-9]*.pkg.tar.zst | grep -vE '^\.|/$' || true
      bsdtar -tf "$OFFLINE_DIR"/nvidia-open-lts-*.pkg.tar.zst | grep -vE '^\.|/$' || true
    } | sort | uniq -d || true
  )"
  if [[ -n "$conflicts" ]]; then
    die "nvidia-open and nvidia-open-lts share files, refusing to ship both:
     $conflicts"
  fi
fi

total=0
for f in "${selected_files[@]}"; do
  sz="$(stat -c %s "$f")"
  total=$(( total + sz ))
done
log "offline repo ready: $OFFLINE_DIR (${#OFFLINE_PKGS[@]} packages, $((total / 1024 / 1024)) MiB)"
