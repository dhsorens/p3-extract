//! Minimal reproduction of ISSUE-0002-B, distilled from Plonky3's `p3_util::linear_map`.
//!
//! Each function below isolates one "borrow escapes / is captured" shape so we can
//! tell whether they are one aeneas bug or several:
//!
//!  - `iter`     : escaping borrow through a returned iterator, NO closure.
//!  - `keys`     : escaping borrow through a returned iterator built with a `map` closure.
//!  - `index_of` : NOT an escaping borrow (returns `Option<usize>`), but a closure
//!                 captures a borrow `&k` and is passed to `position`.
//!
//! All are safe Rust (category B): they must extract, not be masked.

pub struct LinearMap<K, V>(Vec<(K, V)>);

impl<K: Eq, V> LinearMap<K, V> {
    /// Escaping borrow, no closure. Simplest case.
    pub fn iter(&self) -> impl Iterator<Item = &(K, V)> {
        self.0.iter()
    }

    /// Escaping borrow built with a `map` closure that returns a borrow.
    pub fn keys(&self) -> impl Iterator<Item = &K> {
        self.0.iter().map(|(k, _)| k)
    }

    /// Escaping borrow built with a `map` closure that returns a borrow.
    pub fn values(&self) -> impl Iterator<Item = &V> {
        self.0.iter().map(|(_, v)| v)
    }

    /// No escaping borrow, but a closure captures `&k` and is passed to `position`.
    pub fn index_of(&self, k: &K) -> Option<usize> {
        self.0.iter().position(|(kk, _)| kk == k)
    }
}
