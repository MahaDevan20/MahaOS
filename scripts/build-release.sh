#!/usr/bin/env bash
# Build every release artifact in one command: the local packages in repo/x86_64
# (clean chroot) and then the ISO in out/ with its manifest, checksum and
# repo-origin check. Equivalent to running scripts/build-repo.sh and
# scripts/build-iso.sh in order.
#
# Run as your normal user (the two scripts elevate only what needs root), or as
# root with MAHAOS_ALLOW_ROOT=1 on a host without an interactive sudo prompt.
#
# Usage: scripts/build-release.sh [--force]
set -euo pipefail

# shellcheck source=scripts/lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

"$PROJECT_ROOT/scripts/build-repo.sh" "$@"
"$PROJECT_ROOT/scripts/build-iso.sh"
