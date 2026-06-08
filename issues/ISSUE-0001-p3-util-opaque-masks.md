# ISSUE-0001: p3-util — opaque/exclude masks for unsupported Rust

- **Crate / tier:** p3-util (Tier 0)
- **Stage:** charon + aeneas (multiple root causes; all handled by masking)
- **Symptom:** First raw run produced an aeneas crash (`Not_found` in `trait_impl_is_builtin`) and 31–37 errors; logs under `logs/p3-util/`.
- **Root cause:** p3-util exercises several features outside the safe-Rust subset:
  - `const` blocks containing `while` loops (`POWERS_OF_3`, `LOG2_TO_EXP`) → aeneas "Internal error".
  - `pretty_name` / `apply_to_chunks` pull in `core::str::pattern::Pattern` → `trait_decl_id` not found (this triggered the hard crash).
  - **serde** derives pull in `serde_core`'s mutually-recursive `Serialize`/`Serializer`/`SerializeSeq`… traits → unsupported (recurring across ALL p3 crates).
  - `transpose::*`, `reverse_slice_index_bits_chunks`, `flatten_to_base`, `reconstitute_from_base`: raw-pointer deref/casts, `&raw mut`, inline asm (prefetch) → unsafe, out of scope.
- **Fix location:** `harness/crates/p3-util/charon-flags`
- **Fix type:** opaque-mask (scalar-first policy) + exclude (serde, array_serialization)
- **Decision:** Pure masking, no fork edit. serde handling is **recurring** — see note below; consider a shared default flag set once 2–3 crates confirm the same pattern.
- **Status:** fixed-locally
- **Re-test:** `scripts/extract.sh p3-util`

**serde note (recurring):** every Plonky3 crate derives Serialize/Deserialize. `--exclude 'serde::*'`
+ `--exclude 'serde_core::*'` (plus the crate's own serde-impl module) is the lever. When this
repeats, promote it to a shared default rather than per-crate. Tracks toward a project-wide policy.
