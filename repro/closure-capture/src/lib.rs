//! Isolates the `index_of`-shaped closure: captures a borrow `&k`, returns `bool`.

/// CONTROL: a regular function comparing two borrowed values. Extracts cleanly.
pub fn plain_eq(p: &(u32, u32), k: &u32) -> bool {
    &p.0 == k
}

fn apply_pred<F: Fn(&(u32, u32)) -> bool>(f: F, x: &(u32, u32)) -> bool {
    f(x)
}

/// Closure CAPTURES the borrow `k` and returns `bool` (no escaping borrow),
/// routed through a generic `Fn` bound.
pub fn via_capture(pair: &(u32, u32), k: &u32) -> bool {
    apply_pred(|p| &p.0 == k, pair)
}

/// Isolation probe: closure captures the borrow `k` but has a trivial body that
/// does NOT project/return a borrow of the argument (just dereferences the
/// captured `k`). Tests whether capturing a borrow alone triggers the
/// InterpUtils.ml:877 region-visitor error independently of the non-endable one.
pub fn capture_only(pair: &(u32, u32), k: &u32) -> bool {
    apply_pred(|_p| *k == 0, pair)
}

/// Most minimal 877 trigger: an argument-less closure that merely captures the
/// borrow `k`.
fn run<F: Fn() -> bool>(f: F) -> bool {
    f()
}

pub fn capture_minimal(k: &u32) -> bool {
    run(|| *k == 0)
}
