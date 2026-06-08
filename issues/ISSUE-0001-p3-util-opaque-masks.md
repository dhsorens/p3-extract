# ISSUE-0001: p3-util — category-A/C opaque masks (legitimate)

- **Crate / tier:** p3-util (Tier 0)
- **Stage:** charon (flags)
- **Category:** A + C (legitimately opaque under the strict policy)
- **What's masked (and why it's allowed):**
  - **A — unsafe / asm:** `transpose::*` (raw-ptr deref/casts, `&raw mut`, prefetch asm),
    `branch_hint` (inline asm), `reverse_slice_index_bits_chunks` (`unsafe swap_nonoverlapping`),
    `flatten_to_base` / `reconstitute_from_base` (`unsafe` Vec ptr casts). Scalar path is the spec.
  - **C — external / non-functional:** `serde::*`, `serde_core::*`, `array_serialization::*`
    (de)serialization; `pretty_name` (debug-only `type_name` string formatting).
- **Fix location:** `harness/crates/p3-util/charon-flags`
- **Fix type:** opaque-mask / exclude (policy-compliant)
- **Decision:** These stay masked permanently. The serde exclude is **recurring** across all p3
  crates — promote to a shared default once 2–3 crates confirm it.
- **Status:** done (A/C masks finalized)
- **Note:** category-B items that were *temporarily* masked in the phase-1 smoke test have been
  **unmasked** and split into real fork-fix issues: [[ISSUE-0002]] (closures/borrows),
  [[ISSUE-0003]] (Iterator/ExactSizeIterator core model), [[ISSUE-0004]] (const blocks with loops).
- **Re-test:** `scripts/extract.sh p3-util`
