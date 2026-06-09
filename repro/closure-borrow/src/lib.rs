//! Ultra-minimal ISSUE-0002-B reproduction. Concrete types, no iterators.

/// CONTROL: a regular function returning a borrow projection of its argument.
/// This extracts cleanly (like `LinearMap::iter`).
pub fn plain(p: &(u32, u32)) -> &u32 {
    &p.0
}

fn apply<'a, F: Fn(&'a (u32, u32)) -> &'a u32>(f: F, x: &'a (u32, u32)) -> &'a u32 {
    f(x)
}

/// FAILS: the exact same projection, but routed through a closure's `Fn::call`
/// body. aeneas raises "Can't end abstraction N as it is set as non-endable"
/// while synthesizing the closure body.
pub fn via_closure(pair: &(u32, u32)) -> &u32 {
    apply(|p| &p.0, pair)
}
