#!/usr/bin/env bash
# Re-run just the Lean build for one crate against the shared harness package
# (e.g. after editing the Aeneas Lean support lib or hand-tweaking generated Lean).
# Does NOT re-run charon/aeneas.
#   scripts/lake-build.sh <p3-crate>
set -euo pipefail
P3_EXTRACT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CRATE="${1:?usage: lake-build.sh <p3-crate>}"
LLBC_NAME="${CRATE//-/_}"
NS=""
IFS='_' read -ra parts <<< "$LLBC_NAME"
for p in "${parts[@]}"; do NS="$NS$(printf '%s' "${p:0:1}" | tr '[:lower:]' '[:upper:]')${p:1}"; done
cd "$P3_EXTRACT_DIR/harness"
lake build "$NS"
