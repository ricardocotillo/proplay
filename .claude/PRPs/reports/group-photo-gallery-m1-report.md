# Implementation Report: Group photo gallery, Milestone 1 (backend and rules)

## Summary
Server side of the gallery: album policy, `syncAlbum` + `onGalleryPhotoWritten` trigger, `setAlbumCover` callable, Firestore rules for `groups/{id}/photos` and `groups/{id}/albums`, the `photos` index, `storage.rules` (live rules plus `group_gallery/`), the `storage` section of `firebase.json`, tests and docs. Nothing is deployed and the app is untouched.

## Assessment vs Reality

| Metric | Predicted (Plan) | Actual |
|---|---|---|
| Complexity | Large (whole feature) | M1 as planned |
| Files (M1) | ~12 | 11 updated + 6 new |

## Tasks Completed

| # | Task | Status |
|---|---|---|
| 1 | Server policy + unit tests | Done (11 tests) |
| 2 | `syncAlbum`, trigger, `setAlbumCover` | Done |
| 3 | Emulator tests | Done (15 in `gallery.test.mjs`, 1 trigger case) |
| 4 | Firestore rules, rules tests, index | Done (16 new rules tests) |
| 5 | `storage.rules`, `firebase.json` | Done |
| 5b | Docs | Done (ARCHITECTURE, README, CLAUDE, AGENTS) |
| 5c | Gate | Done; deploy checklist handed to the user |

## Validation Results

| Level | Status | Notes |
|---|---|---|
| TypeScript build | Pass | `npm run build` |
| Unit tests | Pass | 101/101 |
| Emulator suite | Pass | gallery 15/15, rules 206/206, trigger 13/13, others unchanged |
| Storage rules validator | Pass | no errors or warnings (validated from inline source) |
| Firestore rules | Pass | compiled and exercised by the emulator (206/206) |

## Deviations from Plan
- None in behavior. The Firebase MCP validator resolved `source_file` against the main checkout, not this worktree, so Storage rules were validated from inline text and the Firestore rules by the emulator.
- The plan was not archived to `completed/`: Milestone 2 is still pending.

## Issues Encountered
None.

## Next Steps
- [ ] User deploy checklist (Task 5c), in order: functions; re-fetch live Storage rules and diff against `storage.rules`, then `deploy --only storage,firestore:indexes`; wait for the index to build; diff `firestore.rules` against the console, then `deploy --only firestore:rules`; check that profile, group and banner uploads still work.
- [ ] Review (`/code-review`), commit, PR (`/prp-pr`).
- [ ] Start Milestone 2 after M1 is merged and deployed.
