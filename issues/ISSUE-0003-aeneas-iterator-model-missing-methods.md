# ISSUE-0003: aeneas Lean core model missing Iterator / ExactSizeIterator methods

- **Crate / tier:** first seen in p3-util (Tier 0) `zip_eq`, `linear_map`
- **Stage:** aeneas
- **Category:** B (must fix in fork — safe Rust)
- **Symptom (exact):** aeneas aborts items with:
  ```
  When retrieving the builtin information for trait decl 'core::iter::traits::iterator::Iterator',
  could not find the information for item '<X>'. The model defined in the Lean library seems to be
  missing the corresponding field.
  ```
  for **X ∈ {size_hint, position, map}**, and the same for
  `core::iter::traits::exact_size::ExactSizeIterator` item **len**.
- **Root cause:** The Aeneas builtin model of the `Iterator` / `ExactSizeIterator` traits (the
  trait-method ↔ Lean-field mapping) does not declare these methods, so any code using them — or any
  custom impl that sets them (e.g. `zip_eq::ZipEq`'s `ExactSizeIterator`) — can't be modeled.
- **Fix location:** `repos/aeneas` — the builtin trait-info table (OCaml, the "builtin information for
  trait decl" lookup) **and** the corresponding structure in the Lean core lib
  `repos/aeneas/backends/lean` (add `size_hint`, `position`, `map`, `len` fields/methods so the
  generated impls typecheck). Rebuild: `build-aeneas.sh` then `lake-build.sh`.
- **Fix type:** aeneas-codefix (core model)
- **Tractability:** **most tractable of the p3-util B items** — additive, mechanical. Good first fork fix.
- **Decision:** General, not Plonky3-specific → **upstream-worthy**.
- **Status:** open (diagnosed; not yet fixed)
- **Re-test:** `scripts/extract.sh p3-util`
- **Note:** charon translates these fine — purely an aeneas core-model gap.
