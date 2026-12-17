# Signing a MahaOS release

The release ISO and its checksums are signed with **your** GPG key. No key is
created, generated, exported or stored by this repository or by any script in
it. `keys/` is gitignored; keep your private key outside git.

Status: `scripts/sign-release.sh` is `IMPLEMENTED (untested)` until you supply a
key and run it once. The script refuses to run if no secret key matches.

## 1. Create your release key (you do this once)

Use your normal keyring (`~/.gnupg`), or a keyring inside the ignored `keys/`
directory if you prefer to keep it with the project:

```bash
# Recommended: your normal keyring, protected by a passphrase
mkdir -p ~/.gnupg && chmod 700 ~/.gnupg
gpg --full-generate-key
```

Choose RSA 4096 or Ed25519, give a name and an email for the release key, and
set a strong passphrase. Then list the secret key and note the long key ID or
fingerprint:

```bash
gpg --list-secret-keys --keyid-format=long
```

If you keep the keyring inside the project instead, it must be under the
ignored `keys/` directory and you must export `GNUPGHOME` for every command:

```bash
mkdir -p keys/gnupg && chmod 700 keys/gnupg
export GNUPGHOME="$PWD/keys/gnupg"     # keys/ is gitignored
gpg --full-generate-key
gpg --list-secret-keys --keyid-format=long
git check-ignore keys/gnupg            # must print the path
```

Never commit `keys/`, a private key file (`*.key`, `*.gpg`, `*.pem`) or your
passphrase. `tests/security/check-secrets.sh` fails if such a file becomes
tracked.

## 2. Build the release candidate

From the repository root, with the release build done:

```bash
./scripts/build-release.sh
sha256sum -c out/mahaos-<date>-x86_64.iso.sha256
```

## 3. Sign the ISO and SHA256SUMS

One command creates `out/SHA256SUMS` (ISO + manifest checksums) and detached
ASCII-armored signatures `out/SHA256SUMS.asc` and
`out/mahaos-<date>-x86_64.iso.asc`:

```bash
./scripts/sign-release.sh --key <KEYID>
# or: MAHAOS_SIGNING_KEY=<KEYID> ./scripts/sign-release.sh
# or choose a specific ISO: ./scripts/sign-release.sh --key <KEYID> out/mahaos-<date>-x86_64.iso
```

The script only uses a key that already exists in your keyring; it never
creates a key. `gpg` asks for your passphrase to unlock the secret key.

The equivalent commands, if you prefer to run them by hand:

```bash
cd out
sha256sum mahaos-<date>-x86_64.iso mahaos-<date>-x86_64.iso.manifest.txt > SHA256SUMS
gpg --armor --detach-sign --local-user <KEYID> \
  -o mahaos-<date>-x86_64.iso.asc mahaos-<date>-x86_64.iso
gpg --armor --detach-sign --local-user <KEYID> \
  -o SHA256SUMS.asc SHA256SUMS
```

## 4. Publish the public key

Only the **public** key is shared:

```bash
gpg --armor --export <KEYID> > out/mahaos-release-key.asc
```

Publish `mahaos-<date>-x86_64.iso`, its `.manifest.txt`, `SHA256SUMS`,
`SHA256SUMS.asc`, `mahaos-<date>-x86_64.iso.asc` and
`mahaos-release-key.asc` together.

## 5. Verify a download (anyone)

```bash
gpg --import mahaos-release-key.asc
gpg --verify out/SHA256SUMS.asc out/SHA256SUMS
( cd out && sha256sum -c SHA256SUMS )
gpg --verify out/mahaos-<date>-x86_64.iso.asc out/mahaos-<date>-x86_64.iso
```

All three checks must succeed: the signature on `SHA256SUMS`, the checksum of
the ISO against `SHA256SUMS`, and the detached signature on the ISO itself.

## 6. Keep the private key safe

- Back it up offline and encrypted, for example:
  `gpg --export-secret-keys --armor <KEYID> > /media/offline/mahaos-release-secret.asc`
  (store it offline with mode `600`, never inside this repository).
- Create a revocation certificate while the key still works:
  `gpg --output /media/offline/mahaos-revoke.asc --gen-revoke <KEYID>`.
- If the key is lost or the passphrase is forgotten, you cannot sign with that
  key ID again. Publish a revocation certificate and create a new key.
- Never paste the passphrase or private key into chat, logs, commits or build
  output.
