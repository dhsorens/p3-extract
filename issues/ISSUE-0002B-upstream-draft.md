# ISSUE-0002-B — upstream issue draft (Aeneas)

Ready-to-file draft for AeneasVerif/aeneas. **Not yet filed** (per user: self-fix first, file if stuck).
Records the full diagnosis + minimal repro so we can escalate at any time.

## Title
Cannot synthesize a closure's `Fn::call` / `FnMut::call_mut` body when it returns a borrow
reprojected from a borrow argument ("Can't end abstraction N as it is set as non-endable")

## Minimal repro (`repro/closure-borrow/`)
```rust
// CONTROL — extracts cleanly:
pub fn plain(p: &(u32, u32)) -> &u32 { &p.0 }

fn apply<'a, F: Fn(&'a (u32, u32)) -> &'a u32>(f: F, x: &'a (u32, u32)) -> &'a u32 { f(x) }

// FAILS — same projection, routed through a closure:
pub fn via_closure(pair: &(u32, u32)) -> &u32 { apply(|p| &p.0, pair) }
```
Extract: `charon cargo --preset=aeneas` then `aeneas -backend lean -split-files -print-error-emitters`.

## Symptom
```
[Error] Can't end abstraction 4 as it is set as non-endable
Source: 'src/lib.rs', lines 17:10-17:18      (the closure |p| &p.0)
Compiler source: interp/InterpBorrows.ml, line 1203
```
The closure's `Fn::call` body is emitted as `sorry`; `via_closure` then fails "because of previous error".

## What we established
- **Not iterator-related.** First seen via `LinearMap::keys/values` (`.iter().map(closure)`) and
  `index_of` (`.position(closure)`), but a control `iter() -> impl Iterator<Item=&_>` with **no
  closure** extracts fine, and the failure reproduces with **no iterator at all** (above).
- **Not generics-related.** Reproduces with concrete `u32`.
- **Closure-specific.** `plain` (identical body, regular fn) extracts cleanly; only the closure
  `call`/`call_mut`/`call_once` path fails. The closure captures nothing.
- **Mechanism (from `-log InterpBorrows,Interp`):** synthesizing the closure `call` for
  `(&'2 closure, (&'0 (u32,u32),)) -> &'1 u32`, the return shared-borrow `SB@2 = &u32` sits inside a
  **frozen** abstraction `abs@4`. Ending `SB@2` (`end_borrow_aux`, InterpBorrows.ml:968) requires
  ending its `OuterAbs(4,0)` = `abs@4`, which is frozen / non-endable → error at
  `InterpBorrows.ml:1203`. The closure call has extra input region abstractions (one for the
  closure-environment ref `&'2 closure` plus the tupled borrow arg) vs the single-region plain fn;
  the return borrow's abstraction ends up frozen and the synthesis nonetheless tries to end it.
- **Not already fixed upstream:** `AeneasVerif/aeneas` `main` is 1 unrelated commit ahead of our pin
  `39c6a720` (a Lean tactic), same `charon-pin` `9dd7f23c`.

## Open question for maintainers / for the fix
Why does forward synthesis of the closure `call` attempt to *end* the return borrow's (frozen)
abstraction, when the equivalent plain function does not? Is the closure-call region/abstraction
setup (env region + tupled borrow args) producing a frozen abstraction for the return reborrow that
should instead be left for the backward function? Fix is somewhere in
`src/interp/InterpBorrows.ml` (end_borrow/give_back/`end_abs_aux`:1199) and/or the region-group
setup for closure-call signatures (`src/interp/Interp.ml` region groups, `RegionsHierarchy`).
Soundness-critical — must not end a borrow that escapes to the caller.

## Status
Diagnosed + minimally reproduced. Self-fix is deep symbolic-borrow-model work; **at the "stuck"
escalation threshold.** Repro committed at `repro/closure-borrow/` (and `repro/linear-map-borrows/`).
