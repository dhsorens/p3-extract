# Fork changelog — upstream PR tracking

Detailed record of **every code change** we make to our `charon` / `aeneas` forks, so we can
open clean upstream PRs (`AeneasVerif/charon`, `AeneasVerif/aeneas`) in the right order. One entry
per logical fix. Keep this in sync as fixes land — it is the source of truth for "what did we change
and why".

**Conventions**
- Branch fork fixes from the pinned commit (see `../PINS`; aeneas `39c6a720`, charon `9dd7f23c`).
- The aeneas↔charon symlink means a charon LLBC-schema change forces an aeneas rebuild; order PRs
  charon-first when an aeneas change depends on a charon change.
- "Upstream-worthy" = general (not Plonky3-specific). All entries below are general.
- Before any PR: run that repo's own test suite; add a regression test mirroring the Plonky3 trigger.

**Provenance note:** the rename `p3-fork` → `p3-extract` touched only this infra repo (docs +
`P3_FORK_DIR`→`P3_EXTRACT_DIR` shell var) and required recreating the local opam switch. **No fork
code** was changed by the rename — do not include it in any upstream PR.

---

## PR ordering (current plan)

| order | repo | issue | branch (in our fork) | commit | depends on | status |
|-------|------|-------|----------------------|--------|------------|--------|
| 1 | aeneas | ISSUE-0004 (globals with loops) | `feat/globals-with-loops` | `164c4b53` | none | committed locally, verified |
| 2 | aeneas | ISSUE-0002-A (HRTB closure clause) | `fix/hrtb-trait-clause-erase-regions` | `22b544c4` | none | committed locally, verified |
| 3 | aeneas | ISSUE-0002-C (loop generic-param closure) | `fix/loop-generics-trait-clause-closure` | `bf8007c2` | none | committed locally, verified |
| 4 | aeneas | ISSUE-0003 (Iterator builtin methods) | `feat/iterator-builtin-methods` | — | none (additive) | not started (deferred) |
| 5 | aeneas | ISSUE-0002-B (borrows via iterators) | TBD | — | investigation first | open, NOT attempted (deep) |

PRs 1–3 are independent of each other and of charon → any order / parallel. All branched from the
aeneas pin `39c6a720` (= `origin/main`). **Committed locally only — NOT pushed, no PRs opened.**
`integration/p3-extract-fixes` (`c9bf14a3`) carries all three for day-to-day extraction; `main` is
untouched at the pin. Each PR still needs: aeneas test-suite run + a regression test before filing.

**Files touched so far (all aeneas):** `src/Translate.ml`, `src/extract/Extract.ml`,
`src/extract/ExtractBase.ml` (all ISSUE-0004); `src/llbc/Substitute.ml` (0002-A);
`src/pure/PureUtils.ml` (0002-C). Keep PR branches file-disjoint where possible — note ISSUE-0004 and
0002 do not overlap files, so they cherry-pick cleanly.

---

## aeneas

### [ISSUE-0004] Support globals whose initializer contains loops  — STATUS: fixed-locally, verified

**Branched from:** aeneas `39c6a720` (pinned).
**Trigger:** `p3_util` `POWERS_OF_3` / `LOG2_TO_EXP` — `const` arrays built with a `while` loop.
**Symptom:** bare `Internal error, please file an issue` on the const blocks.
**Why:** charon lowers the `while` loop into a recursive **loop sub-function** of the global's init
function (`trans.loops`). aeneas assumed global init functions have no loops and that
`is_global_decl_body` functions are never extracted as regular functions; the loop sub-functions
inherit `is_global_decl_body`, and — the core gap — their names were never registered (the whole
registration pass is skipped for global bodies).

**Files / functions changed (4 coordinated edits):**

1. `src/Translate.ml` — `export_global`
   - Removed `[%sanity_check] … (trans.loops = [] && trans.bodies = [])`.
   - Now, when `trans.loops`/`trans.bodies` are non-empty, emits them via
     `ReorderDecls.group_reorder_fun_decls` + `export_functions_group_scc` **before**
     `Extract.extract_global_decl`, so the global body can refer to them.
   - **Relocated** the `export_global` definition to *after* `export_functions_group_scc` (it was
     before) so that machinery is in scope. Left a pointer comment at the old site. (Its only
     references are the partial-application at the export dispatch + the `GlobalGroup` use site, so the
     move is safe.) ⚠️ **PR-cleanliness note:** the relocation inflates the diff (~122 lines moved).
     For the PR, consider a minimal alternative (e.g. a forward ref, or hoisting only a small helper)
     to keep review easy.

2. `src/Translate.ml` — name-registration loop (the `FunDeclId.Map.values trans_funs` fold)
   - Narrowed the "skip global bodies" guard from `if is_global` to
     `if is_global && trans.loops = [] && trans.bodies = []`, so loop-bearing globals reach
     `extract_fun_decl_register_names`.

3. `src/extract/Extract.ml` — `extract_fun_decl_register_names`
   - Filter the registered `funs` list: keep a function iff `not is_global_decl_body || loop_id <> None`
     — i.e. drop the init function itself (registered as the global) but keep its loop sub-functions.

4. Relaxed three `[%sanity_check] (not is_global_decl_body)` to
   `(not is_global_decl_body) || loop_id <> None`:
   - `src/extract/Extract.ml` — `extract_fun_decl`
   - `src/extract/Extract.ml` — `extract_fun_decl_gen`
   - `src/extract/ExtractBase.ml` — `ctx_add_fun_decl`

**Verification:** `scripts/extract.sh p3-util` no longer errors on `lib.rs:95/102/116/122`; generated
`harness/src/P3Util/Funs.lean` has `POWERS_OF_3_loop{,.body}` + `POWERS_OF_3` (and `LOG2_TO_EXP`),
loop fns emitted before the global. Full `lake build` of these is still blocked by the unrelated
ISSUE-0002 holes in the same file (file is partial), so end-to-end Lean typecheck of the globals is
pending 0002.

**Pre-PR TODO:** run aeneas test suite (regression on normal globals/functions); add a regression test
(`const` with a `while` loop); minimize the `export_global` relocation diff.

---

### [ISSUE-0003] Iterator / ExactSizeIterator builtin methods  — STATUS: deferred (not started)

Planned (when 0002 unblocks emission of the `ZipEq` impls): add `map`/`position`/`size_hint` (Iterator)
and `len` (ExactSizeIterator) to the builtin model — `src/extract/ExtractBuiltinLean.ml`
(`lean_builtin_trait_decls`, ~lines 1045/1049) and, per user direction (model in core lib),
`backends/lean/Aeneas/Std/Core/Iter.lean`. The warning is non-fatal (falls back to external axioms),
so this is additive. Decide struct-field vs collect-style default-fn against the real generated
`ZipEq` records. No code written yet.

---

### [ISSUE-0002] Closures (FnMut/FnOnce), closures returning borrows, iterator Item type-var  — STATUS: scoping

Splits into **three distinct aeneas bugs** (compiler sources confirmed via `-print-error-emitters`):

| sub | trigger (p3_util) | error | compiler source | layer |
|-----|-------------------|-------|-----------------|-------|
| 0002-A | `apply_to_chunks` (lib.rs:470) `H: FnMut(&[I::Item])` | `Internal error` | `llbc/Substitute.ml:172` → `Translate.ml:289` | type substitution / HRTB |
| 0002-B | `index_of`/`values`/`keys` (linear_map 31/97/104) `impl Iterator<Item=&_>` | `Can't end abstraction N … non-endable` | `interp/InterpBorrows.ml:1203` + `interp/Interp.ml:550` | symbolic borrow model |
| 0002-C | `from_iter` `for (k,v) in iter` loop (linear_map 123) | `Could not find: type_var_id: 2 from ExtractBase.Item` | `extract/ExtractBase.ml:484` (names map miss) | extraction / type-var scoping |

Root-cause leads (pre-fix):
- **0002-A:** `generic_args_of_params_erase_regions` asserts `tref.trait_decl_ref.binder_regions = []`,
  but a `FnMut(&[…])` clause is higher-ranked (`for<'a> …`) so it carries binder regions.
- **0002-B:** returning a borrow that points into the map via an iterator adapter; the backward-function
  / region-abstraction model marks the abstraction non-endable. Deepest of the three.
- **0002-C:** the `from_iter` loop body references the iterator's associated `Item` type-var
  (`type_var_id 2`) which isn't registered in the extraction names map.

#### 0002-C — loop generic-param filtering drops a type var referenced by a kept trait clause — STATUS: fixed-locally, verified

**File / function:** `src/pure/PureUtils.ml` — `filter_generic_params_used_in_texpr`.
**Why:** this pass computes which generic params a loop function needs by walking the loop
*expression* and keeping params whose ids appear. It keeps trait clauses by `clause_id`, but never
looks at the *type* of a kept clause. For `LinearMap::from_iter`'s `for (k,v) in iter` loop, the kept
clause is `T : IntoIterator<Item=(K,V), IntoIter=Clause1_IntoIter>`, whose type mentions the type var
`T`. `T` appears nowhere else in the loop body, so it was filtered out of the loop's type params while
the `IntoIterator T …` input still referenced it → `Could not find: type_var_id: 2 from
ExtractBase.Item` (rendered as `sorry /- … -/` in the output).
**Fix:** after visiting the expression, take a **transitive closure** — for each kept trait clause
(`clause_id ∈ clause_ids`), visit its `.generics` to add the type vars / const generics / further
clauses it references, iterating to a fixed point. Strictly conservative (only ever keeps *more*
params), and the same `generics_filter` drives both the loop signature and the call-site args, so they
stay consistent.
**Verified:** `from_iter_loop{,.body}` now bind `{K} {V} {T} {Clause1_IntoIter}` with
`IntoIterator T (K × V) Clause1_IntoIter`; zero `type_var_id` references remain in `Funs.lean`. Error
count for p3-util dropped 6→4 (only 0002-A and 0002-B remain).
**Pre-PR TODO:** run aeneas test suite; this is an independent, small PR (no charon dependency).

#### 0002-A — `apply_to_chunks` higher-ranked (HRTB) closure clause — STATUS: fixed-locally, verified

**File / function:** `src/llbc/Substitute.ml` — `generic_args_of_params_erase_regions`.
**Why:** it asserted `tref.trait_decl_ref.binder_regions = []`. `H: FnMut(&[I::Item])` desugars to
`for<'a> H: FnMut(&'a [I::Item])`, so the trait clause's `trait_decl_ref` is a *region binder* with a
non-empty `binder_regions` — the assert blew up (`Substitute.ml:172`, reached from
`Interp.ml:197 symbolic_instantiate_fun_sig`).
**Fix:** replace the assert with: erase all regions as before (`erase_regions_subst`'s `r_subst` maps
*every* region — free and bound — to `RErased`), then, if the `trait_decl_ref` still has a non-empty
region binder, **collapse it** with `subst_remove_binder_zero empty_bound_sb_subst` (charon-ml
helper): drops the now-vacuous binder level and shifts the inner type/const-generic/clause de Bruijn
variables down by one. Safe because after erasure there are no surviving region usages, and the
helper does the de Bruijn bookkeeping correctly (naively clearing `binder_regions` would risk
off-by-one de Bruijn indices in the general case).
**Verified:** `apply_to_chunks` now extracts; generated `apply_to_chunks_loop.body` has a well-formed
`FnMut H (Slice Std.U8) Unit` instance and uses `.call_mut func s2`. p3-util error count 4→3.
**PR-ordering note:** this touches `src/llbc/Substitute.ml` but uses only existing charon-ml helpers —
**no charon change needed**, independent aeneas PR. **Pre-PR TODO:** aeneas test suite; add a
regression test with a `for<'a> FnMut(&'a _)` bound.

#### 0002-B — closures/iterator-adapters that touch borrows — STATUS: open, NOT attempted (deep)

`index_of` (`linear_map.rs:31`), `values` (`:97`), `keys` (`:104`):
`Can't end abstraction N as it is set as non-endable` at `interp/InterpBorrows.ml:1203`.
During forward symbolic execution `region_can_end` is hard-coded `false` (`interp/Interp.ml:284`), so
the input region abstractions created in `InterpStatements.ml:511` are non-endable; these bodies try to
end one mid-body. This is **core borrow / backward-function model design work** — a wrong fix risks
*unsound* extraction, so it was deliberately NOT attempted. Note `index_of` returns `Option<usize>`
(no escaping borrow) yet still fails → the trigger is the closure capturing `&k` and/or the `iter()`
borrow, not just the `impl Iterator<Item=&_>` return of `values`/`keys`.
**Trace finding (`-log InterpBorrows`):** for `keys` the non-endable abstraction is
`abs@4 = &'_ Vec<(K,V)> -> SB@4` — a shared borrow of the inner `Vec` escaping through the returned
`impl Iterator<Item=&V>`; the `map` adapter handling tries to end it mid-body. So this is the
"returned iterator borrows self" case (a backward-function/region-model change for borrows escaping
through opaque iterator return types). Likely needs Aeneas-team design input; larger PR than A/C; gate
behind that investigation. Do NOT patch blind — a wrong fix would be unsound.

---

## charon

_No code changes yet._ (The working-tree `M charon.opam` predates our work and is not ours — exclude
from any PR.)
