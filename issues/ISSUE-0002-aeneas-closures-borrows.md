# ISSUE-0002: aeneas — closures (FnMut/FnOnce), closures returning borrows, iterator Item type-var

- **Crate / tier:** first seen in p3-util (Tier 0) `linear_map`, `apply_to_chunks`, `iter_next_chunk_*`; expected to recur widely
- **Stage:** aeneas
- **Category:** B (must fix in fork — safe Rust)
- **Symptoms (exact):**
  - `Could not find: type_var_id: 2 from ExtractBase.Item` — `linear_map.rs:123` (`from_iter` loop) and the `keys`/`values` adapters; the closure body references the iterator's associated `Item` type-var which isn't in scope at extraction.
  - `Can't end abstraction N as it is set as non-endable` — `linear_map.rs:31` (`index_of`), `:97`/`:104` (`values`/`keys`). These return `impl Iterator<Item = &V>`; the closure captures/returns a borrow into the map and aeneas's backward-function/borrow model rejects it.
  - `Could not translate the body of function … ::values/keys/index_of::{impl FnMut<…> …}::call_mut because of previous error` — the `FnMut` closure-impl bodies.
  - `Internal error` at `apply_to_chunks` (lib.rs:470, `H: FnMut(&[I::Item])`) — Compiler source `Translate.ml:289`.
- **Root cause:** aeneas's handling of closures — specifically (1) `FnMut`/`FnOnce` closure-impl body translation, (2) closures that capture or return **borrows** (the non-endable-abstraction borrow model), and (3) resolving the iterator associated `Item` type-var inside generic adapter bodies.
- **Fix location:** `repos/aeneas/src` — closure translation and `symbolic/SymbolicToPure.ml` (backward functions / borrow handling); `Translate.ml:289` for the closure internal-error. **Deepest** of the p3-util B items — likely needs real design work; scope carefully before editing.
- **Fix type:** aeneas-codefix
- **Decision:** General aeneas limitation, not Plonky3-specific → **upstream-worthy**. Tackle after the cheaper core-model gap (ISSUE-0003).
- **Status:** open (diagnosed; not yet fixed)
- **Re-test:** `scripts/extract.sh p3-util`
- **Note:** charon translates all of these without error — purely aeneas-side.
