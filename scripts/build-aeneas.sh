#!/usr/bin/env bash
# Rebuild the aeneas fork after editing it (or after rebuilding charon).
# Produces repos/aeneas/bin/aeneas. Requires the opam switch active (source env.sh).
set -euo pipefail
P3_EXTRACT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAKE="${MAKE:-gmake}"
# Activate the switch if not already active.
[ -n "${OPAM_SWITCH_PREFIX:-}" ] || eval "$(opam env --switch="$P3_EXTRACT_DIR/.opam-switch" --set-switch)"
# Invariant: aeneas/charon must be the symlink to our charon fork.
[ -L "$P3_EXTRACT_DIR/repos/aeneas/charon" ] || { echo "ERROR: repos/aeneas/charon is not a symlink; run setup.sh"; exit 1; }
cd "$P3_EXTRACT_DIR/repos/aeneas"
"$MAKE" build-bin-dir
echo "aeneas rebuilt."
