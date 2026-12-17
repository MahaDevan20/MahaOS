#!/usr/bin/env bash
# Build the packages that are not in the official Arch repos (calamares, ckbcomp,
# mahaos-branding, mahaos-settings, calamares-config) into repo/x86_64/
# using devtools clean chroots. Never builds as root.
#
# Local dependencies: a clean chroot only knows the official Arch mirrors, so a
# package that depends on another package of ours (calamares-config -> calamares)
# would not resolve. Any dependency of ours that is already built is injected
# into the throwaway working copy with `makechrootpkg -I`, for that build only.
# The host pacman.conf and the chroot's own configuration are never modified, and
# nothing carries over to the next build or to a recreated chroot.
#
# Debug symbol packages and makepkg's *-namcap.log / *-package.log files are not
# shipped: they stay out of repo/x86_64/ and out of the repository database.
#
# Usage: scripts/build-repo.sh [--force] [package ...]
#
# Without package names every PKGBUILD under packaging/ is handled. Naming one or
# more packages (directory names) rebuilds only those, which is what a changed
# PKGBUILD needs and avoids recompiling Calamares every time.
set -euo pipefail

# shellcheck source=scripts/lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

if [[ $EUID -eq 0 ]]; then
  # The normal path is "run as your user, devtools elevates itself". A host that
  # cannot prompt for a password (unattended build) can opt in explicitly; the
  # packages are still compiled by makepkg inside the clean chroot.
  [[ "${MAHAOS_ALLOW_ROOT:-0}" == "1" ]] ||
    die "do not run this as root; devtools elevates via sudo itself (set MAHAOS_ALLOW_ROOT=1 to override)"
  warn "running as root because MAHAOS_ALLOW_ROOT=1"
fi
require makepkg repo-add

# Generated documentation is rebuilt from its source of truth before packaging:
# learning/shortcuts.md comes from configs/hypr/hyprland.lua, which the generator
# refuses to document incompletely (see scripts/gen-shortcuts.sh).
"$PROJECT_ROOT/scripts/gen-shortcuts.sh"

# Packages with an unstable soname must be built against the SAME pinned Arch
# archive date as the ISO. The clean chroot otherwise installs today's mirror
# version: on 2026-12-17 Calamares linked libkpmcore.so.14 from today's
# kpmcore 26.12.0 while the ISO shipped pinned kpmcore 26.08.2 (soname 13), so
# the live ISO could not start Calamares. Fetch the pinned package from the
# archive (verified against the archive database SHA-256) and inject it into
# the chroot copy for the packages that link against it.
PINNED_CHROOT_PKGS=(kpmcore)
PINNED_PKG_DIR="$BUILD_DIR/pinned-pkgs"
PINNED_DB_DIR="$BUILD_DIR/pinned-db"
# archive.archlinux.org throttles one long connection, so fetch anything over
# 2 MiB in short range requests (the same reason build-offline-repo does).
archive_download() {
  local url="$1" out="$2" len chunk=$((2 * 1024 * 1024)) got=0 end
  rm -f "$out"
  len="$(curl -fsSI --max-time 60 "$url" |
    awk 'tolower($1) == "content-length:" { print $2 }' | tr -d '\r' | tail -1)"
  if [[ "$len" =~ ^[0-9]+$ ]] && (( len > chunk )); then
    while (( got < len )); do
      end=$(( got + chunk - 1 ))
      (( end >= len )) && end=$(( len - 1 ))
      curl -fsSL --retry 4 --retry-delay 2 --max-time 120 -r "$got-$end" "$url" >>"$out" || return 1
      got=$(( end + 1 ))
    done
  else
    curl -fsSL --retry 4 --retry-delay 2 --max-time 300 -o "$out" "$url"
  fi
}
pinned_archive_pkg() {
  local pkg="$1" pinned archive db repo dir desc filename sha dest
  pinned="$(pinned_date)"
  archive="https://archive.archlinux.org/repos/${pinned}"
  mkdir -p "$PINNED_PKG_DIR" "$PINNED_DB_DIR"
  for repo in extra core; do
    db="$PINNED_DB_DIR/$repo.db.tar.gz"
    if [[ ! -s "$db" ]]; then
      if ! archive_download "$archive/$repo/os/x86_64/$repo.db.tar.gz" "$db.part"; then
        rm -f "$db.part"
        continue
      fi
      mv "$db.part" "$db"
    fi
    dir="$(bsdtar -tf "$db" 2>/dev/null | grep -E "^${pkg}-[0-9][^/]*/desc$" | head -1 || true)"
    [[ -n "$dir" ]] || continue
    desc="$(bsdtar -xOf "$db" "$dir")"
    filename="$(awk '$0 == "%FILENAME%" { getline; print; exit }' <<<"$desc")"
    sha="$(awk '$0 == "%SHA256SUM%" { getline; print; exit }' <<<"$desc")"
    [[ -n "$filename" && -n "$sha" ]] || die "no FILENAME/SHA256SUM for pinned $pkg in $repo"
    dest="$PINNED_PKG_DIR/$filename"
    if [[ ! -f "$dest" || "$(sha256sum "$dest" | awk '{print $1}')" != "$sha" ]]; then
      log "downloading pinned $pkg ($filename)"
      archive_download "$archive/$repo/os/x86_64/$filename" "$dest.part" ||
        die "download failed: pinned $pkg"
      [[ "$(sha256sum "$dest.part" | awk '{print $1}')" == "$sha" ]] || {
        rm -f "$dest.part"
        die "SHA-256 mismatch for pinned $pkg"
      }
      mv "$dest.part" "$dest"
    fi
    printf '%s\n' "$dest"
    return 0
  done
  die "pinned package $pkg not found in the $pinned archive"
}

pinned_inject=()
for pinned_pkg in "${PINNED_CHROOT_PKGS[@]}"; do
  pinned_inject+=(-I "$(pinned_archive_pkg "$pinned_pkg")")
done

CHROOT_BUILD=""
for candidate in extra-x86_64-build core-x86_64-build; do
  if command -v "$candidate" >/dev/null 2>&1; then
    CHROOT_BUILD="$candidate"
    break
  fi
done
[[ -n "$CHROOT_BUILD" ]] || die "devtools not installed: need extra-x86_64-build (pacman -S devtools)"

force=0
only=()
for arg in "$@"; do
  case "$arg" in
    --force) force=1 ;;
    -*) die "unknown option: $arg" ;;
    *) only+=("$arg") ;;
  esac
done

mkdir -p "$REPO_DIR/x86_64" "$LOG_DIR"
REPO_DB="$REPO_DIR/x86_64/mahaos-local.db.tar.zst"

# The package files that belong in the repository: *.pkg.tar.zst only, so
# makepkg's *-namcap.log and *-package.log files can never be picked up by the
# glob, and debug symbol packages are dropped.
shipped_packages() {
  local dir="$1" f base
  for f in "$dir"/*.pkg.tar.zst; do
    [[ -e "$f" ]] || continue
    base="$(basename "$f")"
    case "$base" in
      *-debug-*) continue ;;
    esac
    printf '%s\n' "$f"
  done
}

# Names of the packages this run has already put in the repository. Used both to
# report the database and to inject local dependencies into the chroot.
repo_package_files() {
  find "$REPO_DIR/x86_64" -maxdepth 1 -type f -name '*.pkg.tar.zst' ! -name '*-debug-*' | sort
}

mapfile -t pkgs < <(find "$PROJECT_ROOT/packaging" -mindepth 1 -maxdepth 1 -type d | sort)
(( ${#pkgs[@]} )) || die "no PKGBUILDs found under packaging/"

if (( ${#only[@]} )); then
  selected=()
  for name in "${only[@]}"; do
    [[ -f "$PROJECT_ROOT/packaging/$name/PKGBUILD" ]] ||
      die "no packaging/$name/PKGBUILD"
    selected+=("$PROJECT_ROOT/packaging/$name")
  done
  pkgs=("${selected[@]}")
fi

for dir in "${pkgs[@]}"; do
  name="$(basename "$dir")"
  [[ -f "$dir/PKGBUILD" ]] || { warn "skipping $name (no PKGBUILD)"; continue; }

  if (( ! force )) && compgen -G "$REPO_DIR/x86_64/${name}-[0-9]*.pkg.tar.zst" >/dev/null; then
    log "$name already built (use --force to rebuild)"
    continue
  fi

  log "reviewing PKGBUILD for $name"
  # A PR/build must be able to see what will run. Print the sources line only.
  grep -E '^(pkgname|pkgver|source|sha256sums|md5sums)=' "$dir/PKGBUILD" || true

  # A clean chroot only sees the package directory, so bundle the referenced
  # repository paths into one local tarball. Never downloads anything.
  if [[ -f "$dir/SOURCES" ]]; then
    log "bundling sources from $dir/SOURCES"
    rm -f "$dir/$name-assets.tar.zst"
    ( cd "$PROJECT_ROOT" && tar --zstd -cf "$dir/$name-assets.tar.zst" -T "$dir/SOURCES" ) \
      || die "failed to bundle sources for $name"
  fi

  # Inject the dependencies of ours that are already in the repository, so the
  # clean chroot can satisfy them without touching any pacman configuration.
  # makepkg refuses to run as root, and this script may itself be elevated
  # (MAHAOS_ALLOW_ROOT=1). Reading the srcinfo as the build user is what
  # keeps the local-dependency injection working in that case: without it the
  # dependency list comes back empty and a package that depends on another of
  # ours fails in the chroot with "target not found".
  srcinfo=(makepkg --printsrcinfo)
  if [[ $EUID -eq 0 && -n "${SUDO_USER:-}" && "${SUDO_USER}" != root ]] &&
     command -v runuser >/dev/null 2>&1; then
    srcinfo=(runuser -u "$SUDO_USER" -- makepkg --printsrcinfo)
  fi

  inject=()
  # Packages that link against a pinned-soname library get the pinned copy
  # injected; local package dependencies are added below as before.
  case "$name" in
    calamares) inject+=("${pinned_inject[@]}") ;;
  esac
  while read -r dep; do
    [[ -n "$dep" ]] || continue
    dep="${dep%%[<>=]*}"
    for pkgfile in "$REPO_DIR"/x86_64/"$dep"-[0-9]*.pkg.tar.zst; do
      [[ -f "$pkgfile" ]] || continue
      case "$(basename "$pkgfile")" in *-debug-*) continue ;; esac
      inject+=(-I "$pkgfile")
      log "injecting local dependency $dep into the chroot working copy"
    done
  done < <( cd "$dir" && "${srcinfo[@]}" 2>/dev/null | sed -n 's/^[[:space:]]*depends = //p' )

  log "building $name in a clean chroot with $CHROOT_BUILD"
  # archbuild only understands -h/-c/-r itself; every makechrootpkg option has to
  # be passed after its own `--`, and makepkg's options after a second one.
  ( cd "$dir" && "$CHROOT_BUILD" -- ${inject[@]+"${inject[@]}"} -- -c ) 2>&1 \
    | tee "$LOG_DIR/build-$name.log"

  mapfile -t built < <(shipped_packages "$dir")
  (( ${#built[@]} )) || die "chroot build produced no package for $name"

  for pkgfile in "${built[@]}"; do
    cp -v "$pkgfile" "$REPO_DIR/x86_64/"
    repo-add --remove --quiet "$REPO_DB" "$REPO_DIR/x86_64/$(basename "$pkgfile")"
  done

  # Never leave build artefacts (or a debug package) behind in the PKGBUILD dir.
  rm -f "$dir"/*.pkg.tar.zst "$dir"/*.tar.gz
  rm -f "$dir"/*-namcap.log "$dir"/*-package.log "$dir"/*-prepare.log "$dir"/*-build.log
  rm -f "$dir/$name-assets.tar.zst"
done

# Anything a previous run copied in that must not ship: debug symbols and the
# log files that an older glob could pick up. The database is rebuilt from the
# package list below, so excluded files cannot stay listed either.
rm -f "$REPO_DIR"/x86_64/*-debug-*.pkg.tar.zst "$REPO_DIR"/x86_64/*-namcap.log \
  "$REPO_DIR"/x86_64/*-package.log "$REPO_DIR"/x86_64/*-prepare.log \
  "$REPO_DIR"/x86_64/*-build.log

log "rebuilding local repository database from the shipped packages"
# Regenerate instead of updating, so the database lists exactly the packages that
# ship and a stale entry (for example a debug package from an earlier run) cannot
# survive in it.
rm -f "$REPO_DIR"/x86_64/mahaos-local.db* "$REPO_DIR"/x86_64/mahaos-local.files*
mapfile -t repo_pkgs < <(repo_package_files)
(( ${#repo_pkgs[@]} )) || die "no packages in $REPO_DIR/x86_64; nothing to add"
repo-add --remove --quiet "$REPO_DB" "${repo_pkgs[@]}" 2>&1 | tee -a "$LOG_DIR/repo-add.log"

log "local repo contents:"
find "$REPO_DIR/x86_64" -maxdepth 1 -type f -name '*.pkg.tar.zst' -printf '  %f\n' | sort

# Read the database exactly the way a client does: pacman finds repositories in
# a config and their sync databases under <dbpath>/sync/<repo>.db. Mirror the
# generated database into a throwaway dbpath instead of claiming the packages
# came from a real installation.
tmpdb="$BUILD_DIR/pacman-db"
rm -rf "$tmpdb"
mkdir -p "$tmpdb/sync"
ln -sf "$REPO_DB" "$tmpdb/sync/mahaos-local.db"
printf '[options]\nArchitecture = x86_64\nSigLevel = Never\n\n[mahaos-local]\nServer = file://%s/x86_64\n' \
  "$REPO_DIR" >"$tmpdb/pacman.conf"
log "pacman -Sl mahaos-local (from $REPO_DB):"
pacman -Sl --config "$tmpdb/pacman.conf" --dbpath "$tmpdb" mahaos-local ||
  warn "could not read the generated database with pacman -Sl"
