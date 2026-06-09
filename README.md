# p3-extract

Cleanly and correctly extract [Plonky3](https://github.com/Plonky3/Plonky3) through the
**Charon → LLBC → Aeneas → Lean** verification pipeline, by iterating on fixes to our own
forks of [Charon](https://github.com/AeneasVerif/charon) and
[Aeneas](https://github.com/AeneasVerif/aeneas).

A crate is **done** (`lean-ok`) when Charon emits LLBC, Aeneas emits Lean, and the generated
Lean compiles (`lake build`). SIMD/`unsafe`/asm is marked opaque (scalar-first).

## Quick start

```sh
scripts/setup.sh     # one-time: forks, builds, Plonky3 clone, Lean toolchain
source env.sh
scripts/extract.sh p3-util
scripts/status.sh
```

## Layout

- `CLAUDE.md` — the operating manual (the iteration loop, commands, opaque cheat-sheet, rebuild matrix).
- `ROADMAP.md` — per-crate status board, bottom-up by dependency tier.
- `issues/` — one file per diagnosed extraction problem (`INDEX.md` auto-generated).
- `scripts/` — `setup.sh`, `extract.sh` (core driver), `build-charon.sh`, `build-aeneas.sh`, `lake-build.sh`, `status.sh`.
- `harness/<crate>/` — generated Lean + `lakefile.toml`, `charon-flags`, `STATE`.
- `repos/` — the charon/aeneas forks and the Plonky3 clone (gitignored; commits pinned in `PINS`).

See `CLAUDE.md` for everything else.
