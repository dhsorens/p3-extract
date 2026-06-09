# CLAUDE.md — Plonky3 → Lean extraction loop (operating manual)

This repo drives **Plonky3** through the **Charon → LLBC → Aeneas → Lean** pipeline,
iterating on fixes to our **forks** of Charon and Aeneas until each crate extracts cleanly.

**Goal / success bar (per crate):** Charon emits LLBC with no errors **and** Aeneas emits
Lean with no errors **and** the generated Lean **compiles** (`lake build`). That is `lean-ok`.

**Scope policy:** SIMD intrinsics, `unsafe`, inline asm → **always mark opaque** via Charon
flags (scalar-first). Never try to extract them. Real pipeline bugs → fix in the fork.

This is the **direct Charon-driven** pipeline (`charon cargo --preset=aeneas`), *not* the
`cargo-hax` frontend used by the sibling `../rust-verif/hax-aeneas` project.

---

## Topology (three repos)

| repo | location | what it is |
|------|----------|------------|
| infra (this) | `p3-extract/` | scripts, docs, ROADMAP, issues, Lean harness |
| charon fork | `repos/charon/` | `git@github.com:dhsorens/charon`, `upstream`=AeneasVerif/charon |
| aeneas fork | `repos/aeneas/` | `git@github.com:dhsorens/aeneas`, `upstream`=AeneasVerif/aeneas |
| Plonky3 | `repos/Plonky3/` | upstream clone (read-only; we never edit Plonky3 source) |

`repos/` is gitignored. Resolved commits live in `./PINS`.

**The symlink invariant:** `repos/aeneas/charon` is a **symlink → `../charon`**. This makes our
charon fork the single source of truth for the LLBC schema across both tools. After ANY charon
change that affects LLBC, rebuild charon **and** aeneas. Never feed aeneas an `.llbc` produced by
a different charon than the symlink points at.

---

## First-time setup

```sh
scripts/setup.sh        # opam switch, fork+clone, build both, symlink, clone Plonky3, pin Lean
source env.sh           # activates opam switch + exports CHARON_BIN/AENEAS_BIN/AENEAS_LEAN_LIB
```

`source env.sh` before any work. On macOS use **`gmake`** (scripts already do).

---

## The loop (run per crate, bottom-up by tier — see ROADMAP.md)

1. **Pick** the lowest-tier crate not `lean-ok` whose deps are all `lean-ok`.
2. **Run** `scripts/extract.sh <crate>` (e.g. `scripts/extract.sh p3-util`).
3. **Classify** the first failure from `harness/crates/<crate>/STATE` (`stage=charon|aeneas|lean`):
   - read the matching log in `logs/<crate>/<ts>-<stage>.log`.
4. **Triage the failing item into A / B / C, then fix accordingly:**
   - **A — opaque OK:** SIMD/AVX/AVX512/NEON/packed intrinsics; `unsafe` raw-pointer deref/casts/transmute; inline `asm`. → opaque-mask in `harness/crates/<crate>/charon-flags`.
   - **C — opaque OK:** `serde`/`serde_core` (de)serialization, `core::fmt`/`Debug`. → mask.
   - **B — MUST FIX, never mask:** any safe-Rust functionality (closures `Fn`/`FnMut`/`FnOnce`, closures returning borrows, custom iterators like `ExactSizeIterator`, `const` blocks with control flow, string `Pattern`, generic trait-impl bodies). → **edit the fork**: charon mistranslation → `repos/charon`; aeneas crash / backend gap / bad Lean codegen / Lean typecheck error → `repos/aeneas` (often `backends/lean` core model).
   - When unsure B vs A: **default to fix** unless it's literally SIMD / `unsafe` ptr ops / inline asm / (de)serialization.
5. **Record** an issue: `issues/ISSUE-NNNN-<slug>.md` (template below).
6. **Implement** the fix.
7. **Rebuild only what changed:**
   - flags only → nothing (re-run extract).
   - charon edit → `scripts/build-charon.sh` **then** `scripts/build-aeneas.sh`.
   - aeneas edit → `scripts/build-aeneas.sh`.
   - Aeneas Lean-lib edit → `scripts/lake-build.sh <crate>` picks it up.
8. **Re-run** `scripts/extract.sh <crate>`; loop until `lean-ok`.
9. **Record** outcome: `scripts/status.sh` (updates ROADMAP + issues/INDEX), close the issue.

**Decision rule (STRICT) — mask only A/C; fix B:** opaque/exclude is allowed ONLY for category A
(SIMD/`unsafe`/asm) and C (serde/fmt). A category-B failure (any safe-Rust functional code) is
**fixed in the fork, never masked** — that is the substance of this project, and downstream crates
depend on those items being genuinely modeled. B fixes are general (not Plonky3-specific) →
mark the issue **upstream-worthy** and file a PR to `AeneasVerif/*` *after* the crate goes green.
Getting a crate green by masking B is NOT "done" — audit `charon-flags` to confirm only A/C entries.

---

## Verified commands

**Extract one crate** (driver does all three stages, logs + writes STATE):
```sh
scripts/extract.sh p3-util
```

**Harness is ONE shared lake package** (`harness/`): Aeneas + Mathlib build once and are reused
across every crate. Generated Lean lives in `harness/src/<NS>/` (NS = PascalCase crate, e.g.
`P3Util`); per-crate working data (`charon-flags`, `STATE`, `llbc/`) lives in
`harness/crates/<crate>/`. `extract.sh` appends one `[[lean_lib]]` per crate to
`harness/lakefile.toml`. The external `*_Template.lean` files are pre-filled with axioms; the
driver promotes them to `TypesExternal.lean`/`FunsExternal.lean` (no-clobber, so hand-edits survive).

**What the driver runs** (for reference / manual debugging):
```sh
# charon — run from inside the crate's source dir to target one workspace member
cd repos/Plonky3/util
$CHARON_BIN cargo --preset=aeneas --dest <p3-extract>/harness/crates/p3-util/llbc [opaque/exclude flags]

# aeneas — LLBC -> Lean, into the shared src tree under the crate's namespace
$AENEAS_BIN -backend lean -split-files -subdir P3Util -dest <p3-extract>/harness/src \
  harness/crates/p3-util/llbc/p3_util.llbc

# lean — build just this crate's lib in the shared package
cd <p3-extract>/harness && lake build P3Util
```

**First Lean build** needs the Mathlib olean cache, or it compiles Mathlib from source for hours:
```sh
cd harness && lake update && lake exe cache get   # one-time, before the first `lake build`
```

Crate→dir mapping: strip `p3-` (`p3-util`→`util`, `p3-uni-stark`→`uni-stark`). Override via
`harness/<crate>/CRATE_DIR`. LLBC basename = crate with `-`→`_` (`p3_util.llbc`).

`--preset=aeneas` bundles: lift associated types, treat Box as builtin, ops/index →
function calls, reconstruct fallible ops + asserts, hide marker traits + allocator,
remove unused self/ADT clauses, unbind item vars, duplicate defaulted methods.

---

## Opaque / exclude cheat-sheet (no Plonky3 edits)

Put flags in `harness/crates/<crate>/charon-flags` as a bash array:
```sh
CHARON_FLAGS=( --opaque 'p3_baby_bear::baby_bear_neon::*'
               --exclude 'p3_field::*::from_raw_parts' )
```

Name-matcher syntax:
- `::`-joined path segments; `*` = glob (any element); `_` = one segment.
- Generics: `a::b::Type<_, _>`.
- Trait impls: `{impl Trait for Type}`, e.g. `p3_monty_31::{impl PackedField for PackedMontyField31Neon}::*`.
- Prefix matching: a shorter pattern matches if all its segments match (so a module path masks everything under it).

Flag meanings: `--opaque PAT` keep signature, drop body. `--exclude PAT` drop entirely.
`--include PAT` whitelist. `--start-from PAT` translate only that call graph (good to avoid
pulling SIMD/deps in at all). Also `--extract-opaque-bodies`, `--translate-all-methods`.

---

## Rebuild matrix

| you edited | run |
|------------|-----|
| `harness/<crate>/charon-flags` | nothing — just `extract.sh` again |
| `repos/charon` (LLBC-affecting) | `build-charon.sh` **then** `build-aeneas.sh` |
| `repos/charon` (CLI/flags only) | `build-charon.sh` |
| `repos/aeneas` (OCaml) | `build-aeneas.sh` |
| `repos/aeneas/backends/lean` (Lean lib) | `lake-build.sh <crate>` |

Rebuild times: charon (minutes), aeneas (minutes), **first `lake build` ~30 min** (builds the
Aeneas Lean stdlib), incremental after. The harness shares one Aeneas Lean-lib build across crates.

---

## Issue file template (`issues/ISSUE-NNNN-<slug>.md`)

```markdown
# ISSUE-NNNN: <short title>

- **Crate / tier:** p3-field (Tier 1)
- **Stage:** charon | aeneas | lean
- **Symptom:** <error line>; log: logs/<crate>/<ts>-<stage>.log
- **Root cause:** <what Rust feature / LLBC construct triggers it>
- **Fix location:** repos/<charon|aeneas>/<file>  (or charon-flags)
- **Fix type:** opaque-mask | charon-codefix | aeneas-codefix | flag-workaround
- **Decision:** <flag vs codefix and why>; upstream-worthy? yes/no
- **Status:** open | fixed-locally | upstreamed(PR#) | wontfix
- **Re-test:** scripts/extract.sh <crate>
```

`scripts/status.sh` regenerates `issues/INDEX.md` from these files' fields, so keep the
`**Stage:**`, `**Fix type:**`, `**Status:**` lines well-formed.

---

## PINS

Current pinned commits are in `./PINS` (written by `setup.sh`). Reproducibility depends on them.
When re-pulling a fork, **re-check `repos/charon/charon/rust-toolchain`** (charon's nightly must
still support Plonky3's Rust edition; verified compatible at setup: edition 2024 ✓).

**Charon must be checked out at the commit aeneas expects** (`repos/aeneas/charon-pin`), NOT
charon main HEAD. Aeneas main is developed against that charon's `charon-ml` API; using a newer
charon breaks the aeneas OCaml build (e.g. `Unbound value Charon.GAstUtils.init_fun_id_of_global`).
`setup.sh` does this automatically. When you bump aeneas, re-read its `charon-pin` and re-checkout
charon to match before rebuilding. Branch your charon fixes from the pinned commit.

The harness Lean toolchain (`harness/lean-toolchain`) **must equal**
`repos/aeneas/backends/lean/lean-toolchain` — not the machine default. `setup.sh` syncs it.

---

## Gotchas

- **Two charon binaries:** `charon` invokes `charon-driver`; both must be on PATH together
  (`env.sh` handles it). A stale `charon-driver` is a silent failure.
- **`charon cargo` builds deps too:** running it in a deep crate pulls its p3 deps unless masked —
  hence bottom-up tiering + `--include`/`--start-from`/opaque masks.
- **Version skew:** the symlink keeps the LLBC schema consistent; rebuild aeneas after any charon
  format change.
- **Renaming the project root breaks the opam switch:** the local `.opam-switch` bakes the project's
  absolute path into ~10 config files (`_opam/lib/ocaml/Makefile.config`, `findlib.conf`,
  `config.status`, …), so moving/renaming the root makes `build-aeneas.sh` fail with
  `Makefile.config: No such file or directory`. The scripts themselves are path-agnostic (they
  resolve the root via `BASH_SOURCE`), but the switch is not relocatable — `rm -rf .opam-switch &&
  scripts/setup.sh` to recreate it (forks/Plonky3 are skipped if already cloned, so only the switch +
  OCaml deps rebuild).
