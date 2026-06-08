# ISSUE-0003: aeneas core model of ExactSizeIterator missing `len`

- **Crate / tier:** first seen in p3-util (Tier 0) `zip_eq`
- **Stage:** lean (typecheck)
- **Symptom:** `P3Util/Funs.lean: \`len\` is not a field of structure core.iter.traits.exact_size.ExactSizeIterator` — the generated `ExactSizeIterator` impl for `ZipEq` sets `len := …`, but the Aeneas core-model structure for `ExactSizeIterator` declares no `len` field.
- **Root cause:** Mismatch between charon's view of the `ExactSizeIterator` trait (has method `len`) and the Aeneas Lean core model (`repos/aeneas/backends/lean` core types), which models `ExactSizeIterator` without the `len` field.
- **Fix location:** `repos/aeneas/backends/lean` (core model) — add the `len` field/method to the `ExactSizeIterator` structure. For now masked via `--exclude 'p3_util::zip_eq::*'`.
- **Fix type:** aeneas-codefix (core-model); opaque-mask now
- **Decision:** General gap, not Plonky3-specific → **upstream-worthy**. Any crate that implements
  `ExactSizeIterator` on a custom adapter will hit this. Fix in the aeneas fork when an
  ExactSizeIterator impl is actually needed downstream.
- **Status:** open (masked-locally)
- **Re-test:** unmask zip_eq in p3-util charon-flags, `scripts/extract.sh p3-util`
