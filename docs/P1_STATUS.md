# P1 milestone status

**Approval scope:** P1 tasks 13–22 in the development roadmap, building on the completed P0 foundation. P2 tasks 23–30 were not started.

## Implemented and covered by automated tests

- Shared input routing and bounded touch tap/drag/pinch gesture recognition; tests exercise synthetic input events.
- Data-driven `AbilityDef`/`EffectDef` resolution for Spark and Frost Nova, including costs, range/line-of-sight checks, cooldowns, area preview, and timed status effects.
- Enemy AI with per-tick action/path-query budget checks and cached-path invalidation for changed targets and grid blockers.
- Stable-ID dialogue and a two-stage quest flow: speak to the guide, then clear Ashfang.
- Inventory/item instances and equipment operations, with events/snapshots and save/load coverage.
- Victory/defeat states and campaign-owned party, quest, inventory, mission-completion, and reward state; tests verify duplicate rewards are prevented and full mission snapshots restore.
- Schema-2 save service using `user://`, canonicalized SHA-256 checksums, temporary-file verification/replacement, backup recovery, payload validation, and schema 1→2 migration.
- A bounded synthetic-only `SYN1` importer that rejects malformed input and preserves unknown sections as opaque bytes; validator and deterministic diagnostic dump checks for content references and ranges.

## Verification evidence

On Godot **4.7.2 stable** (`4.7.2.stable.official.ed1daf0bf`), `./tools/check.sh` completed successfully. It performed editor import/script parsing, ran **83 P0/P1 automated checks**, and loaded the main mission scene headlessly. The passing assertions include all 576 grid coordinate round-trips, P0 regressions, gesture recognition/routing, ability resolution, bounded AI, quest progression, inventory and campaign restore, terminal/reward behavior, save recovery/migration, importer bounds, and validator diagnostics.

## Remaining verification limits

The sandbox has no Android device. Touch gestures were tested with synthetic events, not with a real-device Android smoke test. Windows/Android/iOS export builds and GUI/device lifecycle checks were not performed. The project remains a technical prototype; this report does not claim P2 completion or compatibility with original Allods/Rage of Mages assets or formats.
