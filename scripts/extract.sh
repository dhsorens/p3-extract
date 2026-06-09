#!/usr/bin/env bash
# Core per-crate extraction driver:  charon -> aeneas -> lake build.
#
#   scripts/extract.sh <p3-crate>      e.g. scripts/extract.sh p3-util
#
# Runs the three stages fail-fast, tees each to a timestamped log under logs/<crate>/,
# and writes harness/crates/<crate>/STATE recording the first failing stage (or lean=ok).
#
# Layout:
#   harness/                       ONE shared lake package (aeneas+mathlib built once)
#     lakefile.toml lean-toolchain
#     src/<NS>.lean  src/<NS>/...  generated Lean per crate (NS = PascalCase crate, e.g. P3Util)
#     crates/<crate>/{charon-flags,STATE,llbc/}   per-crate working data
#
# Per-crate Charon flags (e.g. --opaque for SIMD/unsafe) live in
# harness/crates/<crate>/charon-flags as:  CHARON_FLAGS=( --opaque 'pat' ... )
#
# Crate -> source dir defaults to stripping the `p3-` prefix (p3-util -> util).
# Override by putting the dir name in harness/crates/<crate>/CRATE_DIR.
set -uo pipefail

P3_EXTRACT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$P3_EXTRACT_DIR/env.sh"

CRATE="${1:?usage: extract.sh <p3-crate>   e.g. p3-util}"
HARNESS="$P3_EXTRACT_DIR/harness"
LEAN_SRC="$HARNESS/src"
C="$HARNESS/crates/$CRATE"               # per-crate working data
LLBC_DIR="$C/llbc"
LOGDIR="$P3_EXTRACT_DIR/logs/$CRATE"
mkdir -p "$C" "$LLBC_DIR" "$LOGDIR" "$LEAN_SRC"

# crate name -> source dir and llbc basename
if [ -f "$C/CRATE_DIR" ]; then SRCDIR_NAME="$(cat "$C/CRATE_DIR")"; else SRCDIR_NAME="${CRATE#p3-}"; fi
SRCDIR="$P3_EXTRACT_DIR/repos/Plonky3/$SRCDIR_NAME"
LLBC_NAME="${CRATE//-/_}"                 # p3-util -> p3_util
TS="$(date +%Y%m%dT%H%M%S)"

# NS = PascalCase of the rust crate name (p3_util -> P3Util), matching aeneas's namespace.
NS=""
IFS='_' read -ra _parts <<< "$LLBC_NAME"
for _p in "${_parts[@]}"; do
  NS="$NS$(printf '%s' "${_p:0:1}" | tr '[:lower:]' '[:upper:]')${_p:1}"
done

[ -d "$SRCDIR" ] || { echo "ERROR: crate source dir not found: $SRCDIR (set harness/crates/$CRATE/CRATE_DIR)"; exit 2; }

CHARON_FLAGS=()
[ -f "$C/charon-flags" ] && source "$C/charon-flags"

write_state() {  # stage result [issue]
  printf 'crate=%s stage=%s result=%s issue=%s\n' "$CRATE" "$1" "$2" "${3:-}" > "$C/STATE"
}

echo "=== extract $CRATE (src=$SRCDIR_NAME, llbc=$LLBC_NAME, ns=$NS) ==="

# ---------------------------------------------------------------- stage 1: charon
LOG="$LOGDIR/$TS-charon.log"
echo "[charon] -> $LOG"
( cd "$SRCDIR" && "$CHARON_BIN" cargo --preset=aeneas --dest "$LLBC_DIR" "${CHARON_FLAGS[@]+"${CHARON_FLAGS[@]}"}" ) 2>&1 | tee "$LOG"
if [ "${PIPESTATUS[0]}" -ne 0 ]; then write_state charon fail; echo "FAILED at charon stage. See $LOG"; exit 1; fi
LLBC_FILE="$LLBC_DIR/$LLBC_NAME.llbc"
[ -f "$LLBC_FILE" ] || LLBC_FILE="$(ls -1 "$LLBC_DIR"/*.llbc 2>/dev/null | head -1)"
[ -f "$LLBC_FILE" ] || { write_state charon fail; echo "charon produced no .llbc in $LLBC_DIR"; exit 1; }

# ---------------------------------------------------------------- stage 2: aeneas
LOG="$LOGDIR/$TS-aeneas.log"
echo "[aeneas] $LLBC_FILE -> $LEAN_SRC/$NS -> $LOG"
( "$AENEAS_BIN" -backend lean -split-files -subdir "$NS" -dest "$LEAN_SRC" "$LLBC_FILE" ) 2>&1 | tee "$LOG"
if [ "${PIPESTATUS[0]}" -ne 0 ]; then write_state aeneas fail; echo "FAILED at aeneas stage. See $LOG"; exit 1; fi

# ---------------------------------------------------------------- stage 3 prep: lean scaffolding
# Promote external templates (pre-filled with axioms) to real names. Auto-refresh them from the
# freshly regenerated template WHEN unedited (so changing masks doesn't leave stale axioms), but
# PRESERVE hand-edits. A sidecar stores the md5 of the last auto-promoted file to tell them apart.
_md5() { md5 -q "$1" 2>/dev/null || md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
promote_external() {  # base (e.g. FunsExternal)
  local tmpl="$LEAN_SRC/$NS/$1_Template.lean" real="$LEAN_SRC/$NS/$1.lean" side="$LEAN_SRC/$NS/.$1.autopromoted"
  [ -f "$tmpl" ] || return 0
  if [ ! -f "$real" ]; then
    cp "$tmpl" "$real"; _md5 "$real" > "$side"
  elif [ -f "$side" ] && [ "$(_md5 "$real")" = "$(cat "$side")" ]; then
    cp "$tmpl" "$real"; _md5 "$real" > "$side"          # unedited since last promote -> refresh
  elif ! cmp -s "$tmpl" "$real"; then
    echo "  [warn] $1.lean differs from regenerated template and looks hand-edited; left as-is."
    echo "         If masks changed, reconcile it (template: $1_Template.lean)."
  fi
}
promote_external TypesExternal
promote_external FunsExternal
# Root module (don't clobber).
[ -f "$LEAN_SRC/$NS.lean" ] || printf -- '-- Root module for the %s extraction.\nimport %s.Funs\n' "$NS" "$NS" > "$LEAN_SRC/$NS.lean"
# Ensure a lean_lib entry exists for this crate in the shared lakefile.
if ! grep -q "name = \"$NS\"" "$HARNESS/lakefile.toml" 2>/dev/null; then
  printf '\n[[lean_lib]]\nname = "%s"\nsrcDir = "src"\n' "$NS" >> "$HARNESS/lakefile.toml"
fi

# ---------------------------------------------------------------- stage 3: lake build
LOG="$LOGDIR/$TS-lean.log"
echo "[lean] lake build $NS -> $LOG"
( cd "$HARNESS" && lake build "$NS" ) 2>&1 | tee "$LOG"
if [ "${PIPESTATUS[0]}" -ne 0 ]; then write_state lean fail; echo "FAILED at lean stage. See $LOG"; exit 1; fi

write_state lean ok
echo "=== $CRATE: lean-ok ==="
