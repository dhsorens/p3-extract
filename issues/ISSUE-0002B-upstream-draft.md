# ISSUE-0002-B — upstream issue tracking (Aeneas)

> **UPDATE:** ISSUE-0002-B turned out to be **two distinct aeneas bugs**, each with its own isolated
> repro and polished, ready-to-review upstream draft:
> - `issues/upstream/01-closure-returns-borrow-non-endable.md` — closure body **returns** a borrow
>   projection → `Can't end abstraction N as non-endable` (`InterpBorrows.ml:1203`). Repro:
>   `repro/closure-borrow/`.
> - `issues/upstream/02-instantiate-fun-sig-region-visitor-closure-capture.md` — closure **captures**
>   a borrow + takes a borrow arg → `Region ids should not be visited directly` (`InterpUtils.ml:877`).
>   Repro: `repro/closure-capture/` (fn `capture_only`).
>
> The realistic `LinearMap::index_of` hits both at once. **Drafts awaiting user review before filing.**
> The notes below are the original combined diagnosis.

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

## Localization (deepened)
The failure is during **backward-function synthesis**, not forward execution:
`Aeneas__Interp.evaluate_function_symbolic_synthesize_backward_from_return` (`src/interp/Interp.ml:319-428`).
For region group `back_id` it ends that group's *input* abstraction (`:414-423`); the borrow chain
reaches the **return** borrow's abstraction `abs@4`, but `region_can_end` (`:386`) only allows
`back_id` + its ancestor region groups, and `abs@4`'s group is neither → non-endable → error.

**Root cause:** the region-group hierarchy computed for the closure-`call` signature does not relate
the argument-borrow region group and the return-borrow region group, so neither is an ancestor of the
other. Evidence from the LLBC signatures:
- `plain : fn(&'0 (u32,u32)) -> &'? u32` — charon reuses the **same** region for arg and return
  (`&p.0` has the same lifetime as `p`): both `Ref(Var Free 0, …, Shared)`. One region group; the
  backward function ends it cleanly.
- closure `call` — arg and return get **distinct** regions: self `Ref(Free 2,…)`, return
  `Ref(Free 1,…)`, arg-tuple region `Free 0`. The relationship "return borrows from arg" is not
  reflected as a region-group ancestry, so backward synthesis for one group can't end the other's
  abstraction.

`compute_regions_hierarchy_for_sig` (`src/llbc/RegionsHierarchy.ml:40`) builds groups from the SCCs of
**explicit region-outlives** edges only (`:99-100`) plus the borrow structure. The likely fix is on one
of two sides (TBD): (a) **charon** should emit the arg→return region-outlives relationship for closure
`call` signatures (so the hierarchy links the groups), or (b) **aeneas** should derive it from the
input/output borrow structure when building the hierarchy. Soundness-critical — the hierarchy *is* the
borrow-check; must not end a borrow that escapes to the caller.

## Open question for maintainers
Is the missing arg→return region relationship for closure `call` signatures a charon-side omission or
an aeneas regions-hierarchy gap? (Plain functions don't hit it because charon reuses one region for a
same-lifetime reborrow.)

## Status
Diagnosed + minimally reproduced. Self-fix is deep symbolic-borrow-model work; **at the "stuck"
escalation threshold.** Repro committed at `repro/closure-borrow/` (and `repro/linear-map-borrows/`).
