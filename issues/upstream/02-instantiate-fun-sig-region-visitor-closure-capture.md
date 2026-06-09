# [aeneas] instantiate_fun_sig: "Region ids should not be visited directly" for a function that builds a closure capturing a borrow

## Summary

Aeneas fails to translate a function that constructs a closure which **captures a borrow** and is
passed to a generic `Fn`/`FnMut` bound, when the closure also **takes a borrow argument**. Signature
instantiation of the *enclosing* function raises:

```
[Error] Region ids should not be visited directly; the visitor should catch cases that contain region ids earlier.
Compiler source: interp/InterpUtils.ml, line 877
```

(This is a separate bug from "Can't end abstraction N as it is set as non-endable"; a function can hit
both at once — see the notes.)

## Minimal reproduction

```rust
fn apply_pred<F: Fn(&(u32, u32)) -> bool>(f: F, x: &(u32, u32)) -> bool {
    f(x)
}

// FAILS: closure captures the borrow `k` and takes a borrow argument.
pub fn capture_only(pair: &(u32, u32), k: &u32) -> bool {
    apply_pred(|_p| *k == 0, pair)
}
```

```sh
charon cargo --preset=aeneas --dest-file out.llbc
aeneas -backend lean -split-files out.llbc
```

## Expected vs actual

- **Expected:** `capture_only` translates (the closure captures `k : &u32` and returns `bool`).
- **Actual:**

```
[Error] Region ids should not be visited directly; the visitor should catch cases that contain region ids earlier.
Compiler source: interp/InterpUtils.ml, line 877
[Warn ] Could not translate the body of function 'closure_capture::capture_only because of previous error
Definition span: 'src/lib.rs', lines 22:0-24:1
```

The error is in `instantiate_fun_sig` (`src/interp/InterpUtils.ml`, ~line 825): its `map_ty` visitor's
`visit_region_id` is reached, but it is meant to be unreachable ("the visitor should catch cases that
contain region ids earlier"). So a bare `region_id` appears in a type position the visitor does not
expect — apparently the captured borrow's region in the closure's environment type, when the enclosing
function's signature is instantiated.

## Controls (what does NOT fail) — narrows the trigger

```rust
// OK: regular function comparing borrowed values (no closure).
pub fn plain_eq(p: &(u32, u32), k: &u32) -> bool { &p.0 == k }

// OK: closure captures the borrow `k` but takes NO argument.
fn run<F: Fn() -> bool>(f: F) -> bool { f() }
pub fn capture_minimal(k: &u32) -> bool { run(|| *k == 0) }
```

Both translate cleanly. So the trigger is the **combination**: a closure that *captures a borrow*
**and** *takes a borrow argument*, routed through a generic `Fn`/`FnMut` bound. (Capturing a borrow
with no borrow-typed argument is fine; a borrow argument with no captured borrow is fine.)

## Context where we hit it

Reduced from Plonky3's `p3_util::linear_map::LinearMap::index_of`:
`self.0.iter().position(|(kk, _)| kk == k)` — the `position` closure captures `&k` and takes a
`&(K, V)` item. In that fuller example the closure body *also* projects/compares borrows, which
additionally triggers the non-endable-abstraction bug (separate issue, see below).

## Environment

- aeneas `39c6a720` (also present on `main` `5138c03b`; that commit is an unrelated Lean tactic)
- charon `9dd7f23c`
- rustc `nightly-2026-06-01`, Lean `leanprover/lean4:v4.30.0-rc2`

## Related

Companion issue: a closure whose body **returns** a borrow projection (`|p| &p.0`) fails with
`Can't end abstraction N as it is set as non-endable` (`InterpBorrows.ml:1203`) during backward-function
synthesis. The realistic `index_of` example above hits **both** this region-visitor error (on the
enclosing function) and that non-endable error (on the closure body).
