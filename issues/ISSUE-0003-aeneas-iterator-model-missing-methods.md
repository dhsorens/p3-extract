# ISSUE-0003: aeneas Lean core model missing Iterator / ExactSizeIterator methods

- **Crate / tier:** first seen in p3-util (Tier 0) `zip_eq`, `linear_map`
- **Stage:** aeneas
- **Category:** B (must fix in fork — safe Rust)
- **Symptom (exact):** aeneas emits a **non-fatal `[Warn]`** (NOT an abort):
  ```
  When retrieving the builtin information for trait decl 'core::iter::traits::iterator::Iterator',
  could not find the information for item '<X>'. The model defined in the Lean library seems to be
  missing the corresponding field.
  ```
  for **X ∈ {size_hint, position, map}**, and the same for
  `core::iter::traits::exact_size::ExactSizeIterator` item **len**.
- **Root cause:** The Aeneas builtin trait-decl info declares only a subset of the `Iterator`
  methods. Confirmed exact locations:
  - OCaml builtin decl: `repos/aeneas/src/extract/ExtractBuiltinLean.ml`
    — `lean_builtin_trait_decls`, the `Iterator` entry (~line 1049) lists only
    `next/step_by/enumerate/take`; the `ExactSizeIterator` entry (~line 1045) lists **no** methods.
  - Lean structure: `repos/aeneas/backends/lean/Aeneas/Std/Core/Iter.lean` — the
    `core.iter.traits.iterator.Iterator` structure (line 50) has fields `next/step_by/enumerate/take`;
    `core.iter.traits.exact_size.ExactSizeIterator` (line 192) has only `iteratorInst`.
- **REFINED FINDING (this matters for sequencing & for whether a fix is even required):**
  The warning is **non-fatal**. The handler at `repos/aeneas/src/extract/Extract.ml:2859` *falls
  back* to computing a name from the LLBC and **emits the method as an external axiom**. The current
  partial run already produced fillable axioms in `harness/src/P3Util/FunsExternal_Template.lean`:
  `core.iter.traits.iterator.Iterator.{size_hint,map,position}.default` and
  `core.iter.traits.exact_size.ExactSizeIterator.len.default` (plus a referenced
  `core.iter.adapters.map.Map` adapter type). So this is the **same recoverable pattern as `collect`**
  (which is modeled purely via an `mk_fun` → `.default` mapping, not a struct field).
- **Open modeling decision (resolve before editing):** these are *default methods* in Rust.
  Two options: (a) **collect-pattern** — add `mk_fun` mappings + `.default` functions in `Iter.lean`,
  do NOT add struct fields (lowest breakage; existing impl records unchanged); (b) **struct-field** —
  add fields to the `Iterator`/`ExactSizeIterator` structures + register in the builtin methods list,
  which then forces **every** existing builtin impl record (StepBy, Range, slice `Iter`/`ChunksExact`,
  vec `IntoIter`, …) to populate the new fields. Prefer (a) unless an emitted impl record genuinely
  needs the field (e.g. `ZipEq`'s overridden `size_hint`/`len`).
- **BLOCKED ON SEQUENCING:** the items that actually exercise this (`zip_eq::ZipEq`'s `Iterator` /
  `ExactSizeIterator` impls) are **not emitted at all** right now — they sit behind the *same crate's*
  fatal errors ISSUE-0004 (const blocks) and ISSUE-0002 (closures/type-var). The `ZipEq` impl records
  are absent from the partial `Funs.lean`. **0003 cannot be validated end-to-end until 0004 and 0002
  are fixed** and aeneas emits complete output. → **Do 0004 and 0002 first**, then revisit 0003 and
  decide field-vs-default against real generated records.
- **Fix location:** `repos/aeneas/src/extract/ExtractBuiltinLean.ml` (+ `Iter.lean` if option b).
  Rebuild: `build-aeneas.sh` then `lake-build.sh`.
- **Fix type:** aeneas-codefix (core model)
- **Tractability:** additive/mechanical, but **gated behind 0004/0002** for validation; the warning
  itself is recoverable, so this may not be a hard blocker for `lean-ok`.
- **Decision:** General, not Plonky3-specific → **upstream-worthy**.
- **Status:** open (diagnosed; deferred until 0004/0002 fixed)
- **Re-test:** `scripts/extract.sh p3-util`
- **Note:** charon translates these fine — purely an aeneas core-model gap.
