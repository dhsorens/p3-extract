#!/usr/bin/env bash
# One-time, idempotent setup for the Plonky3 -> Lean extraction loop.
#
#   - creates a local opam switch (OCaml 5.3.0) with the Aeneas deps
#   - forks AeneasVerif/charon and AeneasVerif/aeneas into github.com/dhsorens (via gh)
#   - clones the forks into repos/ with `upstream` remotes
#   - builds charon, symlinks it into aeneas, builds aeneas
#   - clones Plonky3
#   - pins the harness Lean toolchain to the Aeneas backend's toolchain
#   - records resolved commits in ./PINS and smoke-tests the binaries
#
# Re-running skips steps already done. Safe on macOS (uses gmake).
set -euo pipefail

P3_EXTRACT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$P3_EXTRACT_DIR"
REPOS="$P3_EXTRACT_DIR/repos"
SWITCH="$P3_EXTRACT_DIR/.opam-switch"
MAKE="${MAKE:-gmake}"
FORK_OWNER="${FORK_OWNER:-dhsorens}"

OCAML_VERSION="ocaml-base-compiler.5.3.0"
OPAM_DEPS=(ppx_deriving visitors easy_logging zarith yojson core_unix odoc \
           ocamlgraph menhir ocamlformat.0.27.0 unionFind progress domainslib)

say() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }

# ---------------------------------------------------------------- prereqs
say "Checking prerequisites"
for tool in git gh rustup cargo opam "$MAKE" elan lake; do
  command -v "$tool" >/dev/null 2>&1 || { echo "MISSING prerequisite: $tool"; exit 1; }
done
gh auth status >/dev/null 2>&1 || { echo "gh not authenticated (run: gh auth login)"; exit 1; }

# ---------------------------------------------------------------- opam switch
if [ ! -d "$SWITCH" ]; then
  say "Creating local opam switch ($OCAML_VERSION)"
  opam switch create "$SWITCH" "$OCAML_VERSION" --no-install
fi
eval "$(opam env --switch="$SWITCH" --set-switch)"
say "Installing OCaml dependencies"
opam install -y "${OPAM_DEPS[@]}"

# ---------------------------------------------------------------- forks + clones
mkdir -p "$REPOS"
fork_and_clone() {
  local upstream="$1" name="$2" dest="$REPOS/$2"
  if [ -d "$dest/.git" ]; then echo "$name already cloned"; return; fi
  say "Forking and cloning $upstream -> $FORK_OWNER/$name"
  gh repo fork "$upstream" --clone=false --default-branch-only >/dev/null 2>&1 || true
  # small settle for the fork to materialize
  git clone "git@github.com:$FORK_OWNER/$name.git" "$dest"
  git -C "$dest" remote add upstream "https://github.com/$upstream.git" 2>/dev/null || true
  git -C "$dest" fetch upstream --quiet || true
}
fork_and_clone "AeneasVerif/charon" "charon"
fork_and_clone "AeneasVerif/aeneas" "aeneas"

# ---------------------------------------------------------------- pin charon to aeneas's expectation
# Aeneas main is developed against a specific charon commit (its charon-ml API must match).
# Building charon at bleeding-edge main breaks the aeneas build (e.g. unbound GAstUtils values),
# so we check charon out at the commit aeneas pins. We branch our charon fixes from here.
CHARON_PIN="$(grep -vE '^[[:space:]]*#' "$REPOS/aeneas/charon-pin" | head -1 | tr -d '[:space:]')"
if [ -n "$CHARON_PIN" ]; then
  say "Pinning charon to aeneas's expected commit ($CHARON_PIN)"
  git -C "$REPOS/charon" fetch upstream --quiet || true
  git -C "$REPOS/charon" checkout -q "$CHARON_PIN"
fi

# ---------------------------------------------------------------- build charon
say "Building charon (installs pinned rust nightly on first run; this is slow)"
( cd "$REPOS/charon" && "$MAKE" build-charon-rust )
[ -x "$REPOS/charon/bin/charon" ] || { echo "charon build did not produce bin/charon"; exit 1; }

# ---------------------------------------------------------------- symlink + build aeneas
say "Linking aeneas -> local charon fork (single source of truth for LLBC schema)"
if [ ! -L "$REPOS/aeneas/charon" ]; then
  rm -rf "$REPOS/aeneas/charon"
  ln -s ../charon "$REPOS/aeneas/charon"
fi
say "Building aeneas"
( cd "$REPOS/aeneas" && "$MAKE" build-bin-dir )
[ -x "$REPOS/aeneas/bin/aeneas" ] || { echo "aeneas build did not produce bin/aeneas"; exit 1; }

# ---------------------------------------------------------------- Plonky3
if [ ! -d "$REPOS/Plonky3/.git" ]; then
  say "Cloning Plonky3"
  git clone https://github.com/Plonky3/Plonky3.git "$REPOS/Plonky3"
fi

# ---------------------------------------------------------------- Lean toolchain pin
say "Pinning harness Lean toolchain to the Aeneas backend's toolchain"
AENEAS_LEAN_TOOLCHAIN="$REPOS/aeneas/backends/lean/lean-toolchain"
if [ -f "$AENEAS_LEAN_TOOLCHAIN" ]; then
  cp "$AENEAS_LEAN_TOOLCHAIN" "$P3_EXTRACT_DIR/harness/lean-toolchain"
  echo "harness lean-toolchain = $(cat "$P3_EXTRACT_DIR/harness/lean-toolchain")"
else
  echo "WARNING: aeneas backends/lean/lean-toolchain not found; set harness/lean-toolchain manually"
fi

# ---------------------------------------------------------------- record pins
say "Recording pinned commits in ./PINS"
{
  echo "# Resolved commits at setup time. Update when re-pinning the forks."
  echo "charon   $(git -C "$REPOS/charon"  rev-parse HEAD)"
  echo "aeneas   $(git -C "$REPOS/aeneas"  rev-parse HEAD)"
  echo "Plonky3  $(git -C "$REPOS/Plonky3" rev-parse HEAD)"
} > "$P3_EXTRACT_DIR/PINS"
cat "$P3_EXTRACT_DIR/PINS"

# ---------------------------------------------------------------- smoke test
say "Smoke test"
"$REPOS/charon/bin/charon" version || true
"$REPOS/aeneas/bin/aeneas"  -help | head -1 || true
[ -L "$REPOS/aeneas/charon" ] && echo "symlink OK: aeneas/charon -> $(readlink "$REPOS/aeneas/charon")"

say "Setup complete. Run:  source env.sh  &&  scripts/extract.sh p3-util"
