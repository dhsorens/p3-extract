# ISSUE-0002: aeneas — closures returning borrows / iterator Item type-vars

- **Crate / tier:** first seen in p3-util (Tier 0) `linear_map`; expected to recur widely
- **Stage:** aeneas + lean
- **Symptom:**
  - `Could not find: type_var_id: 2 from ExtractBase.Item` (linear_map `from_iter`, `keys`, `values`)
  - `Can't end abstraction N as it is set as non-endable` (linear_map `index_of` and refs)
  - downstream Lean: `closure K V` type mismatches (`expected a product type, got Option V`)
- **Root cause:** Two distinct aeneas limitations: (1) resolving the associated `Item` type-var
  in generic iterator-adapter trait-impl bodies; (2) the "backward function / non-endable
  abstraction" borrow model when a closure returns a borrow into the captured collection
  (`keys`/`values` return `impl Iterator<Item = &V>`).
- **Fix location:** `repos/aeneas` (genuine codegen/borrow-model gap) — for now masked via
  `harness/crates/p3-util/charon-flags` (`--exclude 'p3_util::linear_map::*'`).
- **Fix type:** opaque-mask now; **aeneas-codefix** later
- **Decision:** Mask to get the crate green. This is a real, general aeneas limitation, NOT
  Plonky3-specific → **upstream-worthy**; revisit as an aeneas fork fix once more crates show
  the same pattern and we understand the priority.
- **Status:** open (masked-locally)
- **Re-test:** unmask in p3-util charon-flags, `scripts/extract.sh p3-util`
