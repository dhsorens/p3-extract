# ISSUE-0004: aeneas "Internal error" on const blocks containing `while` loops

- **Crate / tier:** first seen in p3-util (Tier 0)
- **Stage:** aeneas
- **Category:** B (must fix in fork — safe Rust)
- **Symptom (exact):** `[Error] Internal error, please file an issue` (no further message) on the two
  `const` array initializers, each a block with a `while` loop:
  - `POWERS_OF_3` — `util/src/lib.rs:95-107` (`let mut table=[0u64;41]; while i<41 { table[i]=table[i-1]*3; i+=1 }`)
  - `LOG2_TO_EXP` — `util/src/lib.rs:116-131` (similar, uses `leading_zeros`)
- **Root cause (located):** Compiler sources reported are `interp/Interp.ml:550` (symbolic
  interpretation of the global/const initializer) and `extract/Extract.ml:2859` (extraction of the
  resulting global). aeneas evaluates these compile-time const blocks as global bodies and hits an
  unhandled case — most likely the `while`-loop-with-array-mutation inside a `const`/global initializer.
- **Fix location:** `repos/aeneas` — `interp/Interp.ml` (~550) and/or `extract/Extract.ml` (~2859).
  Determine whether the global initializer should be (a) evaluated to a constant array by charon
  before aeneas sees it, or (b) handled as a loop body by aeneas's global translation.
- **Fix type:** aeneas-codefix (possibly charon-side const-eval — confirm which side should fold the const)
- **Decision:** General → **upstream-worthy**. Medium difficulty (between the core-model gap and the closures).
- **Status:** open (diagnosed; not yet fixed)
- **Re-test:** `scripts/extract.sh p3-util`
- **Note:** charon emits these without error; the failure is aeneas-side.
