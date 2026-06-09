# [aeneas] Cannot translate a closure whose body returns a borrow: "Can't end abstraction N as it is set as non-endable"

## Summary

Aeneas fails to translate a closure (`Fn`/`FnMut`/`FnOnce`) whose body returns a borrow reprojected
from a borrow argument — e.g. `|p: &(u32, u32)| &p.0`. The closure's body is emitted as `sorry` and
aeneas reports:

```
[Error] Can't end abstraction N as it is set as non-endable
Compiler source: interp/InterpBorrows.ml, line 1203
```

The *identical* projection written as a plain function (`fn(&(u32,u32)) -> &u32 { &p.0 }`) translates
without any problem, so this is specific to the closure-call path.

## Minimal reproduction

```rust
// CONTROL — translates cleanly:
pub fn plain(p: &(u32, u32)) -> &u32 {
    &p.0
}

fn apply<'a, F: Fn(&'a (u32, u32)) -> &'a u32>(f: F, x: &'a (u32, u32)) -> &'a u32 {
    f(x)
}

// FAILS — exact same projection, routed through a closure:
pub fn via_closure(pair: &(u32, u32)) -> &u32 {
    apply(|p| &p.0, pair)
}
```

```sh
charon cargo --preset=aeneas --dest-file out.llbc
aeneas -backend lean -split-files out.llbc
```

## Expected vs actual

- **Expected:** `via_closure`'s closure translates like `plain` (the shared reborrow becomes a pure
  projection `(u32 × u32) -> u32`).
- **Actual:** 1 error; the closure's `Fn::call` body is emitted as `sorry`:

```
[Error] Can't end abstraction 4 as it is set as non-endable
Source: 'src/lib.rs', lines 17:10-17:18        (the closure `|p| &p.0`)
Compiler source: interp/InterpBorrows.ml, line 1203
[Warn ] Could not translate the body of function
  '...::via_closure::{core::ops::function::Fn<...closure, (&'_ (u32, u32)), &'_ u32>}::call' ...
```

## Diagnosis (where we got to)

The failure occurs during **backward-function synthesis**, in
`evaluate_function_symbolic_synthesize_backward_from_return`
(`src/interp/Interp.ml`, ~lines 319-428). For region group `back_id` it ends that group's *input*
abstraction (`:414-423`); the borrow chain reaches the **return** borrow's abstraction, but
`region_can_end` (`:386`) only permits `back_id` plus its ancestor region groups, and the return
borrow's abstraction belongs to neither → it is non-endable → `end_abs_aux` raises at
`src/interp/InterpBorrows.ml:1203`.

Root cause appears to be the **region-group hierarchy computed for the closure's `call` signature**:
it does not relate the argument-borrow region group and the return-borrow region group, so neither is
an ancestor of the other.

Evidence from the LLBC signatures:
- `plain`: charon reuses **one** region for the same-lifetime reborrow (arg and return are both
  `&'0 …`). Single region group; backward function ends cleanly.
- closure `call`: arg and return use **distinct** regions with no constraint relating them, so
  `compute_regions_hierarchy_for_sig` (`src/llbc/RegionsHierarchy.ml`, which builds groups from the
  SCCs of explicit region-outlives edges) puts them in unrelated groups.

Open question: should charon emit the arg→return region relationship for closure `call` signatures
(so the hierarchy links the groups), or should aeneas derive it from the input/output borrow
structure? (Soundness-critical — the hierarchy is the borrow check.)

## Context where we hit it

Reduced from Plonky3's `p3_util::linear_map` (`LinearMap::keys`/`values` =
`self.0.iter().map(|(k,_)| k)`). Note the iterator adapter is **not** required: the bug reproduces
with no iterator (above), and a control `iter(&self) -> impl Iterator<Item=&_> { self.0.iter() }`
(returns a borrow through an iterator but uses **no closure**) translates fine — so the trigger is the
closure, not the escaping borrow.

## Environment

- aeneas `39c6a720` (also present on `main` `5138c03b`; that commit is an unrelated Lean tactic)
- charon `9dd7f23c`
- rustc `nightly-2026-06-01`, Lean `leanprover/lean4:v4.30.0-rc2`
