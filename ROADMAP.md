# Plonky3 → Lean extraction roadmap

Process crates **bottom-up by tier**: never start a crate until all its p3 dependencies are
`lean-ok`. SIMD/`unsafe` paths in the concrete-field crates are marked **opaque** (scalar-first).

**States:** `not-started` · `charon-ok` · `aeneas-ok` · `lean-ok` · `blocked(#issue)`

The plan table below is hand-maintained (tiers + ordering). The **live status** block further down
is regenerated from `harness/*/STATE` by `scripts/status.sh` — don't hand-edit it.

> Crate ↔ dir: strip `p3-` (`p3-util`→`util`). The exact Plonky3 crate set is confirmed against
> `repos/Plonky3/Cargo.toml` at setup; adjust tier membership if upstream adds/removes crates.

## Tier 0 — leaf utilities (no p3 deps)
- p3-util
- p3-maybe-rayon

## Tier 1 — core algebra
- p3-field

## Tier 2 — concrete fields (SIMD/`unsafe` impls opaque)
- p3-monty-31
- p3-baby-bear
- p3-koala-bear
- p3-goldilocks
- p3-mersenne-31
- p3-bn254

## Tier 3 — structures & transforms
- p3-matrix
- p3-symmetric
- p3-commit
- p3-dft
- p3-merkle-tree
- p3-challenger
- p3-mds

## Tier 4 — constraints, hashes, mid-level protocols
- p3-air
- p3-fri
- p3-lookup
- p3-sumcheck
- p3-keccak
- p3-keccak-air
- p3-blake3
- p3-blake3-air
- p3-sha256
- p3-poseidon
- p3-poseidon2
- p3-poseidon2-air

## Tier 5 — STARK systems & advanced (last)
- p3-uni-stark
- p3-batch-stark
- p3-whir
- p3-circle
- p3-monolith
- p3-rescue

---

## Live status
<!-- STATUS:BEGIN -->

| crate | stage | result | issue |
|-------|-------|--------|-------|
| p3-util | aeneas | fail | 0002,0003,0004 |

<!-- STATUS:END -->
