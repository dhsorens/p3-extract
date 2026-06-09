# ISSUE-0004: aeneas "Internal error" on const blocks containing `while` loops

- **Crate / tier:** first seen in p3-util (Tier 0)
- **Stage:** aeneas
- **Category:** B (must fix in fork — safe Rust)
- **Symptom (exact):** `[Error] Internal error, please file an issue` (no further message) on the two
  `const` array initializers, each a block with a `while` loop:
  - `POWERS_OF_3` — `util/src/lib.rs:95-107` (`let mut table=[0u64;41]; while i<41 { table[i]=table[i-1]*3; i+=1 }`)
  - `LOG2_TO_EXP` — `util/src/lib.rs:116-131` (similar, uses `leading_zeros`)
- **Root cause (FIXED — actual, not the earlier guess):** charon correctly translates the `while`
  loop inside the const initializer into a recursive **loop sub-function** of the global's init
  function (it lives in `trans.loops`). aeneas had **no support for globals whose initializer
  contains loops** — several places assume a global init function has no loop sub-functions and that
  such functions are never extracted as regular functions. The reported "Internal error" came from a
  cascade of `[%sanity_check]`s, NOT `interp/Interp.ml:550` (that earlier guess was wrong; with
  `-print-error-emitters` the real chain was `Translate.ml:791` → `Extract.ml:2438` →
  `Extract.ml:2075`). The loop sub-functions also inherit the `is_global_decl_body` flag, which every
  downstream guard rejected, and — the real gap — their **names were never registered** (the whole
  registration pass is skipped for global bodies).
- **Fix (4 coordinated changes in `repos/aeneas`, all general):**
  1. `src/Translate.ml` `export_global`: removed the `trans.loops = [] && trans.bodies = []`
     `[%sanity_check]`; now emits the init function's loop/body sub-functions through the normal
     function-group SCC machinery (`ReorderDecls.group_reorder_fun_decls` + `export_functions_group_scc`)
     **before** the global decl that references them. `export_global` was relocated below
     `export_functions_group_scc` so that machinery is in scope (its sole references are the partial
     application + use site, so the move is safe).
  2. `src/Translate.ml` registration loop: narrowed the "skip global bodies" guard from
     `if is_global` to `if is_global && trans.loops = [] && trans.bodies = []`, so loop-bearing
     globals flow into name registration.
  3. `src/extract/Extract.ml` `extract_fun_decl_register_names`: filter the registered `funs` to drop
     the init function (`is_global_decl_body && loop_id = None`) but keep the loop sub-functions
     (`loop_id <> None`).
  4. Relaxed the three `not is_global_decl_body` `[%sanity_check]`s to
     `(not is_global_decl_body) || loop_id <> None`: `extract_fun_decl` and `extract_fun_decl_gen`
     (`src/extract/Extract.ml`) and `ctx_add_fun_decl` (`src/extract/ExtractBase.ml`).
- **Verified:** `scripts/extract.sh p3-util` no longer errors on `lib.rs:95/102/116/122`. Generated
  `harness/src/P3Util/Funs.lean` now contains `POWERS_OF_3_loop.body` / `POWERS_OF_3_loop` (recursive,
  via the `loop` combinator) and `POWERS_OF_3 : Result (Array Std.U64 41#usize)` (and the same for
  `LOG2_TO_EXP`), with the loop functions emitted before the global. NOTE: full `lake build`
  validation of these globals is still blocked because `Funs.lean` remains a *partial* file due to the
  unrelated ISSUE-0002 errors in the same crate; the const-block items themselves extract with no errors.
- **Fix type:** aeneas-codefix
- **Decision:** General Aeneas limitation (const/static initializers with loops), not Plonky3-specific
  → **upstream-worthy**. Before a PR: run the aeneas test suite to check no regression on normal
  globals/functions, and ideally add a regression test (a `const` with a `while` loop).
- **Status:** fixed-locally (aeneas-side; const globals extract cleanly)
- **Re-test:** `scripts/extract.sh p3-util`
- **Note:** charon emits these without error; the fix was entirely aeneas-side.
