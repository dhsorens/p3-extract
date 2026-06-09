# ISSUE-0002: aeneas — closures (FnMut/FnOnce), closures returning borrows, iterator Item type-var

- **Crate / tier:** first seen in p3-util (Tier 0) `linear_map`, `apply_to_chunks`, `iter_next_chunk_*`; expected to recur widely
- **Stage:** aeneas
- **Category:** B (must fix in fork — safe Rust)
- **Symptoms (exact):**
  - `Could not find: type_var_id: 2 from ExtractBase.Item` — `linear_map.rs:123` (`from_iter` loop) and the `keys`/`values` adapters; the closure body references the iterator's associated `Item` type-var which isn't in scope at extraction.
  - `Can't end abstraction N as it is set as non-endable` — `linear_map.rs:31` (`index_of`), `:97`/`:104` (`values`/`keys`). These return `impl Iterator<Item = &V>`; the closure captures/returns a borrow into the map and aeneas's backward-function/borrow model rejects it.
  - `Could not translate the body of function … ::values/keys/index_of::{impl FnMut<…> …}::call_mut because of previous error` — the `FnMut` closure-impl bodies.
  - `Internal error` at `apply_to_chunks` (lib.rs:470, `H: FnMut(&[I::Item])`) — Compiler source `Translate.ml:289`.
- **Root cause / status — this is THREE distinct aeneas bugs (confirmed via `-print-error-emitters`):**
  - **0002-A — `apply_to_chunks` higher-ranked closure clause — FIXED-LOCALLY.** `H: FnMut(&[I::Item])`
    desugars to `for<'a> FnMut(&'a [..])`; `generic_args_of_params_erase_regions`
    (`src/llbc/Substitute.ml`) asserted the trait clause had no region binder. Fix: erase regions then
    collapse the vacuous region binder with `subst_remove_binder_zero`. See FORK-CHANGELOG. Verified.
  - **0002-C — `from_iter` loop type-var dropped — FIXED-LOCALLY.** `filter_generic_params_used_in_texpr`
    (`src/pure/PureUtils.ml`) filtered out a type var (`T`) still referenced by a *kept* trait-clause
    input's type. Fix: transitive closure over kept clauses. See FORK-CHANGELOG. Verified.
  - **0002-B — returning borrows through iterator adapters — STILL OPEN (the deep one).**
    `index_of` (`linear_map.rs:31`), `values` (`:97`), `keys` (`:104`):
    `Can't end abstraction N as it is set as non-endable` at `interp/InterpBorrows.ml:1203`
    (the `Interp.ml:550` line is just the "could not translate body" wrapper). During *forward*
    symbolic execution `region_can_end` is hard-coded `false` (`interp/Interp.ml:284`) so input region
    abstractions (created in `InterpStatements.ml:511`) are non-endable; these closure/iterator-adapter
    bodies trigger an attempt to end such an abstraction mid-body. This is **core borrow /
    backward-function model design work** — a wrong fix risks *unsound* extraction. NOT attempted.
    **Trace finding (`-log InterpBorrows`, 2026-06-09):** for `keys` (linear_map.rs:104) the
    non-endable abstraction is `abs@4 = &'_ alloc::vec::Vec<(K,V)> -> SB@4(^4)` — a **shared borrow of
    the inner `Vec` that escapes through the returned `impl Iterator<Item=&V>`**. The `map` adapter
    handling tries to end this borrow inside the function body, but the region abstraction for an
    escaping borrow is non-endable during forward exec. So `values`/`keys` are the
    "returned iterator holds a borrow of self" case. `index_of` returns `Option<usize>` (no escaping
    borrow) and fails separately on the closure capturing `&k` — same non-endable-abstraction machinery,
    different trigger.
    **SHARPENED via minimal repro (`repro/linear-map-borrows/`, 2026-06-09):** the bug is NOT about the
    borrow escaping through the *outer* function's returned iterator. A control function `iter(&self) ->
    impl Iterator<Item=&(K,V)>` = `self.0.iter()` (escaping borrow, **no closure**) extracts **cleanly**.
    The three failing functions (`keys`, `values`, `index_of`) all fail **inside the closure's
    `FnMut::call_mut` body** (the outer fn only fails "because of previous error"). The closure is modeled
    correctly — `|(k,_)| k : FnMut(&(K,V)) -> &K` becomes pure `(K×V) -> Result (K × closure-state)` (shared
    borrows erased) — but aeneas emits `sorry` for its body, raising the non-endable-abstraction error
    while synthesizing it. So 0002-B = **aeneas fails to synthesize `FnMut::call_mut` for a closure that
    takes a borrow argument and returns/uses a borrow projection of it** (simplest case: `|(k,_)| k`).
    Likely the `&mut self` closure-state region abstraction interacting with the argument/return borrow.
    **Next step:** Step 2 of the plan — test this repro against upstream aeneas (closures are an actively
    evolving area); if not already fixed, targeted soundness-careful fix. A wrong fix would be *unsound*,
    so do NOT patch blind. Repro extract cmd: `charon cargo --preset=aeneas` then `aeneas -backend lean
    -print-error-emitters` (see plan).
- **Fix location:** `repos/aeneas/src` — 0002-B in `interp/` (borrow model) + `symbolic/SymbolicToPure.ml`.
- **Fix type:** aeneas-codefix
- **Decision:** General aeneas limitation, not Plonky3-specific → **upstream-worthy** (A and C are small,
  independent PRs; B is a larger design change).
- **Status:** 0002-A fixed-locally; 0002-C fixed-locally; **0002-B open (deep, not attempted)**. p3-util
  aeneas-stage error count is down from the original to just the 0002-B borrow errors.
- **Re-test:** `scripts/extract.sh p3-util`
- **Note:** charon translates all of these without error — purely aeneas-side.
