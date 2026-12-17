#!/usr/bin/env bash
# Static secrets check on the repository. Fails if a tracked (or untracked,
# non-ignored) file looks like a private key, an access token or a credential
# file. Ignored build output, the local package repository and test evidence
# are not scanned.
#
#   bash tests/security/check-secrets.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

self="tests/security/check-secrets.sh"
fail=0

# 1. No credential files may be tracked or waiting to be committed.
mapfile -t files < <(git ls-files -co --exclude-standard)
bad_paths=0
for f in "${files[@]}"; do
  case "$f" in
    keys/*|.env|.env.*|*.gpg|*.key|*.pem|*.p12|*.pfx|id_rsa|id_rsa.*|id_ed25519|id_ed25519.*)
      printf 'FAIL credential-like path is not ignored: %s\n' "$f"
      bad_paths=$((bad_paths + 1))
      ;;
  esac
done
if (( bad_paths == 0 )); then
  printf 'ok: no credential-like file paths in %d tracked/untracked files\n' "${#files[@]}"
else
  fail=1
fi

# 2. No private key blocks or common access-token formats in file contents.
# The patterns are assembled from pieces so this script does not match itself.
pem="-----BEGIN ([A-Z0-9 ]+ )?PRIV""ATE KEY-----"
aws="AKIA[0-9A-Z]{16}"
gh="gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{20,}"
slack="xox[baprs]-[A-Za-z0-9-]{10,}"
openai="sk-[A-Za-z0-9]{20,}"
google="AIza[0-9A-Za-z_-]{35}"
gl="glpat-[A-Za-z0-9_-]{20}"
pattern="$pem|$aws|$gh|$slack|$openai|$google|$gl"

hits="$(grep -nIE -e "$pattern" -- "${files[@]}" 2>/dev/null | grep -v "^${self}:" || true)"
if [[ -n "$hits" ]]; then
  printf 'FAIL possible secret in tracked files:\n%s\n' "$hits"
  fail=1
else
  printf 'ok: no private key blocks or access tokens found\n'
fi

# 3. The ignore rules that protect keys and env files are still active.
for probe in keys/test.key .env .env.local link.gpg cert.pem; do
  if ! git check-ignore -q --no-index "$probe"; then
    printf 'FAIL .gitignore does not ignore %s\n' "$probe"
    fail=1
  fi
done
if (( fail == 0 )); then
  printf 'ok: keys/, .env and *.gpg/*.key/*.pem are gitignored\n'
  printf 'SECRETS CHECK: PASSED\n'
else
  printf 'SECRETS CHECK: FAILED\n'
fi
exit "$fail"
