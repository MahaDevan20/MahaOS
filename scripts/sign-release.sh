#!/usr/bin/env bash
# Sign a built release: write out/SHA256SUMS and detached ASCII-armored GPG
# signatures for the ISO and SHA256SUMS, using a key that ALREADY exists in
# your keyring. This script never creates, exports or stores a private key.
#
# Usage: scripts/sign-release.sh --key <KEYID> [path/to/mahaos-*.iso]
#        MAHAOS_SIGNING_KEY=<KEYID> scripts/sign-release.sh
#
# <KEYID> is the fingerprint, long key ID or email of your secret key
# (`gpg --list-secret-keys --keyid-format=long`). The key may live in your
# normal ~/.gnupg or in keys/gnupg (gitignored) when GNUPGHOME points there.
# See documentation/release/signing.md for creating the key and for the
# verification commands.
set -euo pipefail

# shellcheck source=scripts/lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

usage() {
  sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
}

KEY="${MAHAOS_SIGNING_KEY:-}"
ISO=""
while (( $# )); do
  case "$1" in
    --key) KEY="${2:-}"; shift 2 ;;
    --key=*) KEY="${1#*=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    -*) die "unknown option: $1" ;;
    *)
      [[ -z "$ISO" ]] || die "only one ISO path may be given"
      ISO="$1"; shift ;;
  esac
done

[[ -n "$KEY" ]] || die "no signing key given: use --key <KEYID> or MAHAOS_SIGNING_KEY (see documentation/release/signing.md)"
[[ "$KEY" != -* ]] || die "invalid key id: $KEY"
require gpg sha256sum

if [[ -z "$ISO" ]]; then
  ISO="$(find "$OUT_DIR" -maxdepth 1 -name 'mahaos-*.iso' -type f | sort | tail -1)"
fi
[[ -n "$ISO" && -f "$ISO" ]] || die "no ISO found (looked in $OUT_DIR); run scripts/build-release.sh first"
ISO_DIR="$(cd "$(dirname "$ISO")" && pwd)"
ISO_NAME="$(basename "$ISO")"
MANIFEST="$ISO_DIR/$ISO_NAME.manifest.txt"

# The key must already exist as a secret key. Nothing is created here.
if ! gpg --batch --list-secret-keys --with-colons -- "$KEY" >/dev/null 2>&1; then
  die "no secret key matches '$KEY'. Create or import your key first (documentation/release/signing.md); this script never generates keys."
fi

log "writing $ISO_DIR/SHA256SUMS"
if [[ -f "$MANIFEST" ]]; then
  ( cd "$ISO_DIR" && sha256sum "$ISO_NAME" "$ISO_NAME.manifest.txt" >SHA256SUMS )
else
  warn "no manifest next to the ISO; SHA256SUMS lists the ISO only"
  ( cd "$ISO_DIR" && sha256sum "$ISO_NAME" >SHA256SUMS )
fi

log "signing $ISO_NAME with key $KEY"
gpg --yes --armor --detach-sign --local-user "$KEY" \
  --output "$ISO_DIR/$ISO_NAME.asc" "$ISO_DIR/$ISO_NAME"
log "signing SHA256SUMS"
gpg --yes --armor --detach-sign --local-user "$KEY" \
  --output "$ISO_DIR/SHA256SUMS.asc" "$ISO_DIR/SHA256SUMS"

[[ -s "$ISO_DIR/$ISO_NAME.asc" ]] || die "signature $ISO_DIR/$ISO_NAME.asc was not written"
[[ -s "$ISO_DIR/SHA256SUMS.asc" ]] || die "signature $ISO_DIR/SHA256SUMS.asc was not written"

printf '\nSigned files in %s:\n' "$ISO_DIR"
printf '  SHA256SUMS\n  SHA256SUMS.asc\n  %s\n  %s.asc\n' "$ISO_NAME" "$ISO_NAME"
printf '\nVerify with:\n'
printf '  cd %q && sha256sum -c SHA256SUMS\n' "$ISO_DIR"
printf '  gpg --verify %q %q\n' "$ISO_DIR/SHA256SUMS.asc" "$ISO_DIR/SHA256SUMS"
printf '  gpg --verify %q %q\n' "$ISO_DIR/$ISO_NAME.asc" "$ISO_DIR/$ISO_NAME"
