# Building MahaOS from a clean machine

This is the release build guide for the MahaOS 0.1 release candidate (M6).
The build host is an Arch-based machine: Arch Linux, CachyOS or Garuda.
The ISO itself is built from Arch Linux packages only, pinned to one
Arch Linux Archive date.

## 1. Host requirements

- x86_64 Arch-based host (tested on CachyOS), about 30 GiB free disk space.
- An internet connection on the build host. The build downloads packages from
  `archive.archlinux.org` (the pinned date) and from the official Arch mirrors
  for the clean chroot. The **installed** system uses normal mirrors.
- `/dev/kvm` is needed only for the QEMU tests, not for the ISO build.
- `git` and `base-devel` (`makepkg`, `repo-add`, `bsdtar`).

Install the host tools (the host package step is the only step that needs your
password for `pacman`):

```bash
sudo pacman -S --needed base-devel git archiso devtools squashfs-tools \
  libisoburn mtools qemu-full edk2-ovmf shellcheck tesseract python3 curl
```

`archiso` provides `mkarchiso`, `devtools` provides `extra-x86_64-build`,
`edk2-ovmf` provides the UEFI firmware for QEMU, and `tesseract` is used by
the GUI test to read screenshots. Nothing from the host's own repositories
(CachyOS, Garuda, `*-v3`) can enter the ISO: `iso/profile/pacman.conf` lists
only `core`, `extra` and the local `mahaos-local` repository, and
`iso/checks/check-repo-origins.sh` fails the build if a package comes from
anywhere else.

## 2. Pinned package date

The package snapshot is pinned in `iso/profile/PINNED_DATE`:

```text
2026/11/01
```

Every Arch package in the ISO and in the offline NVIDIA/guest-tools repository
comes from `https://archive.archlinux.org/repos/2026/11/01/`. The pinned date
is what makes the build repeatable over time. Do not change it for a rebuild
of this release: a different date gives a different ISO and a different
SHA-256. `documentation/development/build.md` explains how to move the pin for
a future release.

## 3. Clean build from scratch: one command

From a fresh checkout, or after removing previous artifacts:

```bash
# Remove old outputs. Some old mkarchiso work files may be root-owned:
sudo rm -rf build/work build/boot-inspect out repo/x86_64
rm -rf build/profile build/cache build/pacman-db

# One documented command for the whole release build:
./scripts/build-release.sh
```

`scripts/build-release.sh` runs `scripts/build-repo.sh` and then
`scripts/build-iso.sh`:

1. **Local packages** (`scripts/build-repo.sh`): builds the PKGBUILDs under
   `packaging/` (`calamares`, `ckbcomp`, `mahaos-branding`,
   `mahaos-settings`, `mahaos-learning`, `mahaos-bootpad`, `mahaos-setup`,
   `calamares-config`) in a clean chroot with `extra-x86_64-build`, copies the
   packages into `repo/x86_64/` and writes `mahaos-local.db.tar.zst` with
   `repo-add`. The script prints each PKGBUILD's `pkgname/pkgver/source`
   lines before building; nothing under `packaging/` downloads at build time.
   `kpmcore` (which Calamares links against with an unstable soname) is
   downloaded from the pinned Arch archive date, checked against the archive
   database SHA-256, and injected into the chroot copy for the Calamares build,
   so the package matches the ISO's `kpmcore` soname.
2. **Offline package repository** (`scripts/build-offline-repo.sh`): if
   `repo/offline/` is missing, `build-iso.sh` downloads the 21 Arch packages
   for guest tools and the NVIDIA open driver from the pinned archive date
   (about 350 MiB), checks each SHA-256 against the signed archive database,
   and writes `mahaos-offline.db.tar.gz` and `OFFLINE_MANIFEST.txt`.
3. **ISO** (`scripts/build-iso.sh`): generates `iso/profile/packages.x86_64`
   from `iso/packages/*.txt`, copies the profile into `build/profile`,
   rewrites the local repo path and the pin date, clears `build/work`, and
   runs `mkarchiso -v -w build/work -o out build/profile`. It then writes the
   package manifest, runs the repo-origin check, and writes the checksum.

The build needs root for `mkarchiso` and for the clean chroot. Run it as your
normal user, so `build-repo.sh` and `build-iso.sh` call `sudo` only inside
their own steps. On a host where an unattended shell cannot answer a password
prompt, set `MAHAOS_ALLOW_ROOT=1` and run as root (the chroot still builds as
the normal build user).

## 4. Output

`out/` then holds:

```text
out/mahaos-<date>-x86_64.iso               # the release ISO (~3.1 GiB)
out/mahaos-<date>-x86_64.iso.sha256        # ISO and manifest checksums
out/mahaos-<date>-x86_64.iso.manifest.txt  # every package + origin + version
out/build.log                              # full mkarchiso log
```

Check the build:

```bash
cd out && sha256sum -c mahaos-<date>-x86_64.iso.sha256 && cd ..
grep -c . out/mahaos-<date>-x86_64.iso.manifest.txt   # package count
```

Signing is a separate step with your own GPG key; see
[signing.md](signing.md) and `scripts/sign-release.sh`.

## 5. Automated tests after a clean build

The full evidence set for M6 is in `tests/evidence/<date>/m6/`:

```bash
export EVIDENCE_DIR=$PWD/tests/evidence/$(date +%F)/m6/gui
./scripts/test-install-gui.sh

# Both installed kernels, snapshot + rollback, then both kernels again:
EVIDENCE_DIR=.../m6/snap ./scripts/test-install-auto.sh --snapshots
EVIDENCE_DIR=.../m6/snap ./scripts/test-install-auto.sh --snapshot-boot
EVIDENCE_DIR=.../m6/snap ./scripts/test-install-auto.sh --boot-installed --kernel both

# Encrypted (EXPERIMENTAL LUKS1) chain:
ENCRYPT=1 LUKS_PASS=mahaos12 EVIDENCE_DIR=.../m6/enc ./scripts/test-install-gui.sh
LUKS_PASS=mahaos12 INSTALL_PASS=mahaos12 EVIDENCE_DIR=.../m6/enc \
  ./scripts/test-install-auto.sh --snapshots
LUKS_PASS=mahaos12 INSTALL_PASS=mahaos12 EVIDENCE_DIR=.../m6/enc \
  ./scripts/test-install-auto.sh --snapshot-boot
LUKS_PASS=mahaos12 INSTALL_PASS=mahaos12 EVIDENCE_DIR=.../m6/enc \
  ./scripts/test-install-auto.sh --boot-installed --kernel both

# Unit tests and static checks:
bash tests/hw/test-hw-detect.sh
bash tests/setup/test-mahaos-setup.sh
bash tests/security/check-secrets.sh
scripts/gen-shortcuts.sh --check
shellcheck -S warning $(git ls-files '*.sh' 'scripts/*' | grep -v '\.py$')
```

All tests use QEMU and a throwaway qcow2 disk under `build/`. They never touch
a real disk or USB stick. Writing a USB stick and booting real hardware are
human steps: see [usb-and-laptop-test.md](usb-and-laptop-test.md).

## 6. Troubleshooting

- `mkarchiso: command not found`: install `archiso`.
- `devtools not installed`: install `devtools` and make sure
  `extra-x86_64-build` or `core-x86_64-build` is in `PATH`.
- `package not found` in the build: the pinned archive date may predate a
  package name, or a name in `iso/packages/*.txt` is wrong. Do not move the
  pin date for this release; fix the name.
- `the chroot's /proc was still mounted`: a package hook held the chroot's
  `/proc`; check the previous build log, remove `build/work`, rebuild.
- `these installed packages belong to no known repository`: a package leaked
  from a host repository; check the build `pacman.conf` and the manifest line.
- `repo/x86_64/` empty: run `./scripts/build-release.sh` (it builds the local
  packages first).
- `Failure while downloading ... calamares-3.4.2.tar.gz` with HTTP 429 or a
  Codeberg block: download the official tarball over IPv4 and check its
  SHA-256:
  ```bash
  curl -4 -L -o packaging/calamares/calamares-3.4.2.tar.gz \
    https://codeberg.org/Calamares/calamares/releases/download/v3.4.2/calamares-3.4.2.tar.gz
  echo "733bbbb00dc9f84874bd5c22960952f317ea2537565431179fa2152b2fbfdccc  packaging/calamares/calamares-3.4.2.tar.gz" | sha256sum -c
  ```
  Then rerun `./scripts/build-release.sh`; makepkg uses the file from the
  package directory. Delete it after the build (do not commit it).
