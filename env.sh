#!/usr/bin/env bash
# Source this before any work in this project:  `source env.sh`
#
# Activates the local opam switch and exports the charon/aeneas binary paths.
# Safe to source before setup.sh has run (it guards on the switch existing).

# Resolve the project root regardless of CWD or how this file is sourced.
if [ -n "${BASH_SOURCE:-}" ]; then
  _p3_self="${BASH_SOURCE[0]}"
else
  _p3_self="${(%):-%x}"   # zsh
fi
export P3_EXTRACT_DIR="$(cd "$(dirname "$_p3_self")" && pwd)"

# Local OCaml switch (created by scripts/setup.sh). Guard so sourcing early is harmless.
if [ -d "$P3_EXTRACT_DIR/.opam-switch" ]; then
  eval "$(opam env --switch="$P3_EXTRACT_DIR/.opam-switch" --set-switch 2>/dev/null)"
fi

# Charon ships TWO binaries: `charon` (the cargo/rustc wrapper) invokes `charon-driver`.
# Both must be discoverable together — putting bin/ on PATH guarantees that.
export CHARON_BIN="$P3_EXTRACT_DIR/repos/charon/bin/charon"
export AENEAS_BIN="$P3_EXTRACT_DIR/repos/aeneas/bin/aeneas"
export AENEAS_LEAN_LIB="$P3_EXTRACT_DIR/repos/aeneas/backends/lean"
case ":$PATH:" in
  *":$P3_EXTRACT_DIR/repos/charon/bin:"*) ;;
  *) export PATH="$P3_EXTRACT_DIR/repos/charon/bin:$PATH" ;;
esac
