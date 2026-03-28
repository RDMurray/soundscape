<!-- Copyright (c) Soundscape Community Contributers. -->

# Direct GRDB Simplification Plan

Last updated: 2026-03-28

## Summary
The GRDB switchover is complete. Production route, reference, POI, graph-read, and cache-maintenance defaults now install through direct GRDB-backed services, and Realm is no longer part of the live cache path.

The next phase is not another backend migration. It is a directness cleanup:
- remove the protocol / contract / DI layers that only existed to keep multiple storage backends alive
- move the concrete GRDB storage implementation into a shared `apps/common` target named `SSGRDB`
- keep the app-facing code easy to follow, with a thin concrete bootstrap surface instead of protocol factories
- keep Realm contained to the iOS migration/import boundary plus the minimum supporting runtime hooks/configuration needed for delayed upgrades

This document is now the source of truth for the direct-GRDB cleanup sequence, shared-boundary direction, containment expectations, validation strategy, and current status.

## Scope
In scope:
- removing the storage protocol / contract / adapter layers that are now legacy multi-backend support
- moving portable GRDB storage code into `apps/common/Sources/SSGRDB`
- shrinking app-owned transitional seams and dead compatibility helpers left behind by the cutover
- keeping validation and docs aligned with the direct-GRDB architecture
- keeping Realm isolated to the migration/import boundary and the minimum supporting runtime hooks/configuration needed for delayed-upgrade handling

Out of scope:
- Android implementation work
- UI redesign unrelated to storage cleanup
- broad feature refactors that are not required to remove backend coupling
- renaming or reshaping public feature APIs unless that directly removes a cleanup blocker
- full Realm deletion unless a future plan is created from new product/operational evidence

## Current Status
Current assessment as of 2026-03-28:
- The direct GRDB cutover is done. Production startup installs GRDB-backed defaults, and the shipped contract bridge is confined to `apps/ios/UnitTests/Support`.
- The largest remaining readability problem is not runtime behavior; it is architecture debt:
  - app-owned code still goes through `StorageServiceRegistry` plus `SoundscapeIOSData` storage service protocols
  - the old `Spatial*Contract` bridge is now confined to `apps/ios/UnitTests/Support`, but those tests still preserve a legacy dispatch shape that production no longer ships
  - Slice 4 cleanup still needs to delete more bridge-era Realm helpers and dead compatibility code now that the shared `SSGRDB` extraction is complete
- The remaining live Realm responsibility is the one-time user-data importer plus the runtime hooks and model/configuration code that still support it.
- The remaining cleanup debt is concentrated in three buckets:
  - contract / protocol / adapter cruft left over from multi-backend support
  - backend-shaped compatibility helpers and dead code around the frozen GRDB cache mirror
  - containment hardening so Realm stays narrow, explicit, and non-expanding while delayed upgrades remain possible
- Slice 1 is complete:
  - `StorageServiceRegistry` no longer imports or constructs `GRDBSpatialCacheMaintenanceService` directly; cache/fallback wiring now installs from `DataContractRegistry+RealmDefaults.swift`
  - the app-owned `ReferenceEntity` / `Intersection` alias hub has been reduced to explicit shared-type extensions/imports
  - the backend boundary checker now fails unexpected app-owned `SoundscapeIOSRealm` imports outside the composition root and approved fallback shim
- Slice 2 is complete:
  - deleted the dead `TileData` compatibility model and removed its stale test/project/checker references
  - trimmed `GRDBSpatialCacheMaintenanceService` down to the smaller production-facing helper surface by deleting dead mirror/address/intersection lookup helpers and folding the remaining mirror scans back into private implementation details
  - rewrote Realm package tests to validate the public GRDB point-of-interest, graph-read, reference-storage, and cache-maintenance surfaces instead of test-only backend-shaped helpers
- Slice 3 is complete:
  - `SSGRDB` now owns the direct GRDB route/reference parameter builders plus the shared route sorting and route-mutation helpers that only depend on shared-domain / `SSGeo` payloads
  - `GRDBRouteStorageService` and `GRDBReferenceStorageService` are reduced to thin iOS-facing wrappers around the shared helpers plus runtime notification/bootstrap behavior
  - direct `SSGRDB` tests now cover the extracted route sorting, parameter assembly, and reversed-route creation paths instead of leaving that logic solely in the Realm-containment target
- The current checkpoint is green on:
  - `bash apps/ios/Scripts/ci/check_data_contract_boundaries.sh`
  - `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`
  - `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`
  - `bash apps/common/Scripts/check_forbidden_imports.sh`

## Cleanup Rules
1. Keep `apps/common` platform-agnostic. `SSGRDB` may live there only if its APIs use `SSGeo` / `SSDataDomain` / `SSDataContracts` payloads rather than Apple-only frameworks.
2. Do not add new production dependencies on Realm object models, app-owned alias shims, or backend-only convenience wrappers.
3. Do not preserve legacy protocol / contract / adapter layers just to soften the cleanup. The default expectation is direct concrete GRDB code.
4. Do not expand the frozen GRDB cache mirror. If a change touches that area, the default expectation is that it shrinks the surface.
5. Use medium, coherent slices. Avoid one-helper churn, but do not mix unrelated cleanup just to make a batch look large.
6. Update this plan in the same change as each cleanup slice.
7. Commit after each completed slice. Use git history as the safety net instead of stretching one cleanup across many unrelated edits.
8. Use the smallest validation set that meaningfully covers the slice. Docs-only slices do not need ceremonial code validation.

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

### Slice 3. Shared Direct GRDB Cleanup
Completed 2026-03-28.

Goals:
- replace the old multi-backend storage abstractions with direct concrete GRDB code
- move portable GRDB storage implementation into `apps/common/Sources/SSGRDB`
- keep Realm contained in iOS as importer/migration support rather than the home of the active storage boundary

Expected work:
- create the shared `SSGRDB` target in `apps/common` for portable GRDB storage code
- move `GRDBUserDataStore` plus portable GRDB query/mutation and service logic into `SSGRDB`, reshaping any Apple-specific APIs to `SSGeo` / shared-domain payloads on the way
- keep only thin iOS bootstrap/runtime integration and any required CoreLocation-facing wrappers in `apps/ios`
- remove `Spatial*Contract` from `apps/common` and `SoundscapeIOSData`
- remove `ContractBacked*` storage adapters and the protocol-shaped service boundary from `SoundscapeIOSData`
- shrink `StorageServiceRegistry` into a thin concrete bootstrap surface over the direct GRDB services, with the long-term intent that it should read as concrete app wiring rather than DI infrastructure
- delete dead bridge support and dead helper code that only existed for the removed contract path
- replace contract-bridge tests with tests that hit the live direct-GRDB code and the thin bootstrap surface

Exit criteria:
- app-owned code no longer depends on the `Spatial*Contract` family or `ContractBacked*` services
- direct GRDB storage code lives in `SSGRDB`, not in the Realm-containment target
- `SoundscapeIOSRealm` is narrower and focused on importer/runtime containment work
- the slice lands in one commit after targeted validation

### Slice 4. Realm Containment Tightening
This is follow-on work after Slice 3, not a deletion slice.

Goals:
- remove dead Realm-era mutation/query helpers that are only still around because the bridge existed
- leave Realm with the smallest possible importer/runtime surface while delayed-upgrade support remains

Expected work:
- split importer/model-projection code from legacy Realm write/query helpers so importer code can remain while dead bridge-era behavior is deleted
- remove dead app-owned files and duplicate helpers once Slice 3 has eliminated their last callsites
- keep preview/test bootstrap paths on the direct GRDB stack instead of recreating contract-era preview stores

Exit criteria:
- no production code path depends on the old Realm-backed route/reference mutation helpers
- obvious dead code and duplicate compatibility helpers from the bridge era are gone
- Realm remains contained without implying near-term deletion

## Validation Strategy
Default checks while Realm remains in the tree:
- `bash apps/common/Scripts/check_forbidden_imports.sh`
- `swift test --package-path apps/common -q`
- `swift test --package-path apps/ios -q`
- `swift build --package-path apps/common --target SSGRDB`
- `swift build --package-path apps/ios --target SoundscapeIOSRealm`
- `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`
- `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`

Use them selectively:
- docs-only slice: no code validation required
- app-surface cleanup: run boundary checks plus targeted iOS validation
- backend-compat cleanup: run boundary checks, package tests, and targeted modularization tests
- shared direct-GRDB cleanup: run common package tests/builds, iOS package tests, boundary checks, and targeted modularization tests

## Acceptance Criteria
The cleanup plan is complete when all of the following are true:
- no production app code depends on the `Spatial*Contract` family, `ContractBacked*` services, or the old contract bridge support
- the active GRDB storage implementation lives in shared `apps/common` code under `SSGRDB`
- app-owned storage wiring reads as thin concrete bootstrap code, not protocol/factory DI infrastructure
- the frozen GRDB cache mirror no longer carries avoidable compatibility growth
- Realm remains contained to the migration/import boundary plus the minimum supporting runtime hooks/configuration needed for delayed upgrades
- if the product later decides Realm can be deleted, that work can start from a separate plan rather than staying implied in this cleanup sequence

## Progress Updates
- 2026-03-24 to 2026-03-27: Completed the direct GRDB cutover, removed the shipped contract bridge from production ownership, deleted the runtime cache shell, and reduced the live Realm responsibility to the one-time importer path.
- 2026-03-27: Verified the post-cutover checkpoint with `check_data_contract_boundaries.sh`, `check_realm_backend_candidate.sh`, `swift test --package-path apps/ios -q`, and `run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-27: Reframed this document from a migration-execution plan into a post-cutover cleanup plan with explicit medium-sized slices and commit cadence.
- 2026-03-27: Completed Slice 1 by moving cache/fallback construction out of `StorageServiceRegistry`, removing the app-wide `ReferenceEntity` / `Intersection` aliases in favor of explicit shared-type imports/extensions, tightening `check_realm_backend_candidate.sh` to police app-owned `SoundscapeIOSRealm` imports, and updating the related unit-test support wiring for the new registry installation surface.
- 2026-03-27: Validated the completed Slice 1 checkpoint with `bash apps/common/Scripts/check_forbidden_imports.sh`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-27: Raised the local Swift package minimum iOS deployment target to iOS 15 in `apps/common/Package.swift` and `apps/ios/Package.swift` so Xcode package builds do not fail on newer concurrency availability checks while the tool-only analyzer package remains macOS-only.
- 2026-03-27: Completed Slice 2 by deleting the dead `TileData` compatibility model, shrinking `GRDBSpatialCacheMaintenanceService` to the remaining production-facing mirror helpers, and updating Realm package tests to assert the public GRDB storage surfaces instead of test-only backend-shaped internals.
- 2026-03-27: Removed the previously planned rollout-gated Realm deletion slice from this plan. Realm now remains explicitly scoped to iOS migration/import containment because delayed upgrades are expected and there is no telemetry basis for scheduling full removal.
- 2026-03-27: Rewrote the next phase around directness cleanup rather than more small backend-compatibility trims. The next active slice is now shared `SSGRDB` extraction plus protocol / contract / DI removal, and the first task in that slice is this plan rewrite.
- 2026-03-27: Started Slice 3 by creating the shared `SSGRDB` target in `apps/common`, moving `GRDBUserDataStore` plus its direct GRDB tests into that target, and leaving only `GRDBUserDataStore+Realm.swift` as the iOS-specific Realm/bootstrap compatibility layer in `SoundscapeIOSRealm`.
- 2026-03-27: Simplified `StorageServiceRegistry` by deleting the per-access service factory closures. The registry now installs and reuses concrete service instances directly, which removes one layer of DI churn while the larger contract/protocol cleanup is still in progress.
- 2026-03-27: Continued Slice 3 by deleting production-only contract serialization helpers from `SoundscapeIOSData` and moving the remaining contract-era route/marker compatibility overloads into `apps/ios/UnitTests/Support/ContractBridgeRealmSupport.swift`, so those overloads are no longer compiled into the app target.
- 2026-03-27: Continued Slice 3 by deleting the production `Spatial*Contract` files from `apps/common` and `SoundscapeIOSData`, removing the production `ContractBacked*` adapters from `StorageServices.swift`, confining the remaining bridge protocols/adapters to `apps/ios/UnitTests/Support`, and trimming the last contract-only Realm compatibility helpers from the production backend files.
- 2026-03-27: Validated the current Slice 3 checkpoint with `bash apps/common/Scripts/check_forbidden_imports.sh`, `swift build --package-path apps/common --target SSGRDB`, `swift test --package-path apps/common -q`, `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-28: Completed Slice 3 by moving shared route/reference parameter assembly, distance sorting, and route mutation helpers out of `SoundscapeIOSRealm` and into `SSGRDB`, leaving the iOS GRDB services as thin runtime/bootstrap wrappers and adding direct `SSGRDB` coverage for the extracted logic.
- 2026-03-28: Validated the completed Slice 3 checkpoint with `bash apps/common/Scripts/check_forbidden_imports.sh`, `swift build --package-path apps/common --target SSGRDB`, `swift test --package-path apps/common -q`, `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.

## Next Steps
1. Start Slice 4 by deleting the remaining bridge-era Realm mutation/query helpers whose last production callers disappeared during the shared `SSGRDB` extraction.
2. Delete the remaining local unit-test contract bridge once dispatch coverage can target the live service surfaces directly.
3. Keep shrinking `StorageServiceRegistry` toward a thin concrete bootstrap surface as the contract-era test bridge becomes more isolated.
4. Only after the remaining Realm migration/import code is substantially isolated, split that importer-specific code into its own smaller target and rename the surviving non-Realm iOS storage target if that still improves clarity.

## Assumptions
- The migration base is the current `modular` branch, not `main`.
- One GRDB database remains the default unless runtime evidence later justifies splitting cache and durable data.
- App-owned stores/loaders remain the default UI observation boundary.
- `SSGRDB` can live in `apps/common` because its active APIs can be expressed in shared-domain and `SSGeo` payloads without importing Apple UI/platform frameworks.
- A thin concrete bootstrap surface in app-owned code is acceptable even though the protocol / DI layers are being removed.
- Delayed upgrades are expected, and there is currently no telemetry basis for scheduling full Realm removal.

## References
- Historical boundary/readiness detail: `docs/plans/artifacts/2026-03-11-realm-readiness-audit.md`
- Historical Realm backend candidate detail: `docs/plans/artifacts/2026-03-11-realm-backend-candidate.md`
- `SSLanguage` maintenance-only plan: `docs/plans/language_modularization_plan.md`
