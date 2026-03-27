<!-- Copyright (c) Soundscape Community Contributers. -->

# GRDB Post-Cutover Cleanup Plan

Last updated: 2026-03-27

## Summary
The GRDB switchover is complete. Production route, reference, POI, graph-read, and cache-maintenance defaults now install through direct GRDB-backed services, and Realm is no longer part of the live cache path.

The remaining work is cleanup and deletion work, not another migration phase. The goals from here are:
- keep the app-facing boundary domain/value/service oriented
- remove app-owned transitional seams that still name backend types directly
- shrink the remaining `SoundscapeIOSRealm` surface in medium, reviewable slices
- delete Realm entirely once the rollout window makes the one-time importer unnecessary

This document is now the source of truth for the post-cutover cleanup sequence, validation expectations, and current status.

## Scope
In scope:
- cleaning up app-owned transitional seams left behind by the cutover
- shrinking backend-shaped compatibility helpers and frozen mirror debt
- keeping validation and docs aligned with the post-cutover architecture
- deleting the one-time Realm importer and remaining Realm infrastructure after rollout confidence is explicit

Out of scope:
- Android implementation work
- UI redesign unrelated to storage cleanup
- broad feature refactors that are not required to remove backend coupling
- renaming or reshaping public feature APIs unless that directly removes a cleanup blocker

## Current Status
Current assessment as of 2026-03-27:
- The direct GRDB cutover is done. Production startup installs direct `StorageServiceRegistry` defaults, and the shipped contract bridge is confined to `apps/ios/UnitTests/Support`.
- The app-facing boundary remains `StorageServiceRegistry` plus the package-owned `SoundscapeIOSData` service protocols.
- The remaining live Realm responsibility is the one-time user-data importer plus the runtime hooks and model/configuration code that still support it.
- The remaining cleanup debt is concentrated in three buckets:
  - app-owned transitional seams such as the `Temp Models/ReferenceEntity.swift` alias hub and app files that still name concrete backend services directly
  - backend-shaped compatibility helpers around the frozen GRDB cache mirror
  - rollout-gated importer deletion and full Realm removal
- Slice 1 is complete:
  - `StorageServiceRegistry` no longer imports or constructs `GRDBSpatialCacheMaintenanceService` directly; cache/fallback wiring now installs from `DataContractRegistry+RealmDefaults.swift`
  - the app-owned `ReferenceEntity` / `Intersection` alias hub has been reduced to explicit shared-type extensions/imports
  - the backend boundary checker now fails unexpected app-owned `SoundscapeIOSRealm` imports outside the composition root and approved fallback shim
- Slice 2 is complete:
  - deleted the dead `TileData` compatibility model and removed its stale test/project/checker references
  - trimmed `GRDBSpatialCacheMaintenanceService` down to the smaller production-facing helper surface by deleting dead mirror/address/intersection lookup helpers and folding the remaining mirror scans back into private implementation details
  - rewrote Realm package tests to validate the public GRDB point-of-interest, graph-read, reference-storage, and cache-maintenance surfaces instead of test-only backend-shaped helpers
- The current checkpoint is green on:
  - `bash apps/ios/Scripts/ci/check_data_contract_boundaries.sh`
  - `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`
  - `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`
  - `bash apps/common/Scripts/check_forbidden_imports.sh`

## Cleanup Rules
1. Keep `apps/common` platform-agnostic and keep app-facing surfaces domain/value/service oriented.
2. Do not add new production dependencies on Realm object models, app-owned alias shims, or backend-only convenience wrappers.
3. Do not expand the frozen GRDB cache mirror. If a change touches that area, the default expectation is that it shrinks the surface.
4. Use medium, coherent slices. Avoid one-helper churn, but do not mix unrelated cleanup just to make a batch look large.
5. Update this plan in the same change as each cleanup slice.
6. Commit after each completed slice. Use git history as the safety net instead of stretching one cleanup across many unrelated edits.
7. Use the smallest validation set that meaningfully covers the slice. Docs-only slices do not need ceremonial code validation.

## Cleanup Sequence
### Slice 1. App-Surface Cleanup
Completed 2026-03-27.

Goals:
- make the active plan reflect the post-cutover state
- remove avoidable app-owned references to concrete backend services
- retire the app-owned `ReferenceEntity` alias/runtime hub without turning this into a weeks-long import churn exercise

Required work:
- keep this plan updated as the first step in the slice
- refactor `StorageServiceRegistry` so it no longer imports or constructs `GRDBSpatialCacheMaintenanceService` directly
- move cache/sync fallback wiring into the existing composition root in `DataContractRegistry+RealmDefaults.swift`
- replace the app-owned `Temp Models/ReferenceEntity.swift` alias hub with explicit extensions/imports over shared types
- tighten boundary checks so stale app-owned `SoundscapeIOSRealm` imports fail once the composition file is the only intentional production import site

Out of scope for this slice:
- full `Route` / `RouteWaypoint` alias removal across the app target if that turns into broad mechanical churn
- importer deletion
- package/product renaming

Exit criteria:
- the plan reads as cleanup/removal work rather than migration-in-flight work
- `StorageServiceRegistry` no longer directly depends on concrete backend cache service types
- the `ReferenceEntity` app-side alias hub is gone or reduced to explicit shared-type extensions with no module-wide aliasing
- the slice lands in one commit after targeted validation

### Slice 2. Backend Compatibility Cleanup
Completed 2026-03-27.

Goals:
- shrink the remaining backend-shaped compatibility helpers without reopening the architecture
- keep cleanup focused on surfaces that are still frozen debt rather than active product architecture

Expected work:
- trim leftover fallback plumbing in `GRDBSpatialCacheMaintenanceService` that only exists to support transitional or test-only behavior
- reduce or delete remaining `TileData`-shaped and backend-shaped helper surfaces that are no longer needed by production code
- keep mirror-backed reads value-oriented where possible instead of reviving backend object transport
- remove stale package/internal compatibility helpers once tests can use narrower fixtures

Exit criteria:
- the mirror-backed cache service has a smaller caller surface and less test-only compatibility plumbing
- dead compatibility helpers are deleted instead of renamed or repackaged
- the slice lands in one commit after targeted validation

### Slice 3. Rollout-Gated Realm Deletion
This is the next slice, but it remains intentionally deferred until rollout confidence is explicit.

Goals:
- remove the one-time importer
- delete the remaining Realm infrastructure and package dependency cleanly

Expected work:
- remove `GRDBUserDataStore.importRealmUserDataIfNeeded()` and the remaining startup/bootstrap calls that prepare Realm before GRDB
- delete Realm object models, configuration, migration helpers, runtime hooks, and the `SoundscapeIOSRealm` package target once nothing production-facing depends on them
- remove or rewrite the now-obsolete boundary scripts/docs that exist only to police the temporary Realm containment boundary

Gate:
- only start this slice when the team explicitly decides that upgrade coverage is sufficient and importer retention is no longer required

Exit criteria:
- production code has no Realm dependency
- the package manifest no longer depends on `realm-cocoa`
- the slice lands in one commit after the broader validation appropriate for full backend deletion

## Validation Strategy
Default checks while Realm remains in the tree:
- `bash apps/common/Scripts/check_forbidden_imports.sh`
- `swift test --package-path apps/common -q`
- `swift test --package-path apps/ios -q`
- `swift build --package-path apps/ios --target SoundscapeIOSRealm`
- `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`
- `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`

Use them selectively:
- docs-only slice: no code validation required
- app-surface cleanup: run boundary checks plus targeted iOS validation
- backend-compat cleanup: run boundary checks, package tests, and targeted modularization tests
- full Realm deletion: run the broader validation set before handoff

## Acceptance Criteria
The cleanup plan is complete when all of the following are true:
- no production app code depends on Realm object models or app-owned Realm alias hubs
- no production app code depends on concrete backend package services except in the intentional composition root
- the frozen GRDB cache mirror no longer carries avoidable compatibility growth
- Realm remains only as long as the rollout window requires the one-time importer
- once the rollout gate is lifted, Realm can be deleted without redesigning feature/business logic

## Progress Updates
- 2026-03-24 to 2026-03-27: Completed the direct GRDB cutover, removed the shipped contract bridge from production ownership, deleted the runtime cache shell, and reduced the live Realm responsibility to the one-time importer path.
- 2026-03-27: Verified the post-cutover checkpoint with `check_data_contract_boundaries.sh`, `check_realm_backend_candidate.sh`, `swift test --package-path apps/ios -q`, and `run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-27: Reframed this document from a migration-execution plan into a post-cutover cleanup plan with explicit medium-sized slices and commit cadence.
- 2026-03-27: Completed Slice 1 by moving cache/fallback construction out of `StorageServiceRegistry`, removing the app-wide `ReferenceEntity` / `Intersection` aliases in favor of explicit shared-type imports/extensions, tightening `check_realm_backend_candidate.sh` to police app-owned `SoundscapeIOSRealm` imports, and updating the related unit-test support wiring for the new registry installation surface.
- 2026-03-27: Validated the completed Slice 1 checkpoint with `bash apps/common/Scripts/check_forbidden_imports.sh`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-27: Raised the local Swift package minimum iOS deployment target to iOS 15 in `apps/common/Package.swift` and `apps/ios/Package.swift` so Xcode package builds do not fail on newer concurrency availability checks while the tool-only analyzer package remains macOS-only.
- 2026-03-27: Completed Slice 2 by deleting the dead `TileData` compatibility model, shrinking `GRDBSpatialCacheMaintenanceService` to the remaining production-facing mirror helpers, and updating Realm package tests to assert the public GRDB storage surfaces instead of test-only backend-shaped internals.

## Next Steps
1. Commit the completed Slice 2 checkpoint after the targeted validation for this backend-compat cleanup batch is green.
2. Hold Slice 3 until the team explicitly decides the Realm importer rollout window is closed.
3. When Slice 3 starts, delete importer/bootstrap hooks and remove the remaining Realm package/runtime infrastructure in one broader cleanup pass.

## Assumptions
- The migration base is the current `modular` branch, not `main`.
- One GRDB database remains the default unless runtime evidence later justifies splitting cache and durable data.
- App-owned stores/loaders remain the default UI observation boundary.
- The route and route-waypoint app alias cleanup is follow-on work only if it still matters after the higher-value app-surface cleanup lands.
- The rollout endgame is still importer-only Realm containment followed by full Realm deletion once the upgrade window is considered complete enough.

## References
- Historical boundary/readiness detail: `docs/plans/artifacts/2026-03-11-realm-readiness-audit.md`
- Historical Realm backend candidate detail: `docs/plans/artifacts/2026-03-11-realm-backend-candidate.md`
- `SSLanguage` maintenance-only plan: `docs/plans/language_modularization_plan.md`
