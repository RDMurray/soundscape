<!-- Copyright (c) Soundscape Community Contributers. -->

# Final Data-Layer Readability Cleanup Plan

Last updated: 2026-03-30

## Summary
The GRDB cutover is complete. The remaining work is not backend migration; it is readability cleanup.

The target end state is:
- production app code uses one app-owned concrete data container instead of a static registry
- bootstrap and file naming describe the actual GRDB-backed architecture
- model helpers are explicit and do not hide storage reads behind extensions
- Realm remains contained to long-lived migration/import/runtime support only

## Scope
In scope:
- replacing the old storage-registry seam with an app-owned concrete data container
- converting production callers in large feature batches
- deleting misleading `Temp Models` and alias residue
- moving backend-specific helpers out of app-owned model code
- rewriting docs and boundary rules to match the cleaned-up shape

Out of scope:
- full Realm deletion
- broad dependency-injection refactors across unrelated app systems
- UI redesign or non-data feature refactors

## Current Status
As of 2026-03-30:
- production route/reference/POI/graph/cache wiring is concrete and GRDB-backed
- previews no longer require a database-shaped fake backend
- the final readability cleanup slices are complete:
  - production callers use `AppContext.shared.dataServices`
  - bootstrap naming and file placement now match the app-data architecture
  - the `Temp Models` / alias residue is gone from production
  - the last app-owned backend compatibility helper file was deleted in favor of backend-local support

## Cleanup Rules
1. Keep `apps/common` platform-agnostic.
2. Do not add new production dependencies on Realm object models or app-owned backend compatibility shims.
3. Prefer large coherent slices over helper-by-helper churn.
4. Update this document in the same change as each implementation slice.
5. Commit after each completed slice.
6. Previews must stay zero-database.

## Cleanup Sequence
### Slice 1. Plan Rewrite
Completed 2026-03-30.

Goals:
- replace the older registry-cleanup plan with the final readability plan
- lock the end-state before more code churn lands

Exit criteria:
- this document describes the final cleanup phase
- the app-container end state is explicit
- Realm retention remains explicit and non-ambiguous

### Slice 2. App Data Container Cutover
Completed 2026-03-30.

Goals:
- replace the old storage-registry seam with a concrete app-owned `AppDataServices` container
- make `AppContext` own the installed data services
- rename bootstrap so it reads as app-data bootstrap, not contract-registry fallback

Expected work:
- move the current route/reference/POI/graph/cache wrapper values under `AppDataServices`
- remove the `Storage*` prefixes from those wrapper types
- add `AppContext.dataServices` and route production callers through `AppContext.shared.dataServices`
- rename `DataContractRegistry+RealmDefaults.swift` to a truthful bootstrap file and rename `configureWithRealmDefaults(...)`

Exit criteria:
- no registry compatibility layer left in production or test bootstrap code
- no production symbol names implying contract-era defaults

### Slice 3. Production Caller Conversion
Completed 2026-03-30.

Goals:
- convert production code in large batches to the new container shape
- keep global access localized to feature entrypoints instead of repeated static lookups

Expected work:
- batch-convert markers/routes UI, location detail/beacon/destination, serialization/cloud sync, and spatial context/preview/behavior helpers
- cache `let data = AppContext.shared.dataServices` at feature entrypoints where repeated access improves readability
- rewrite registry-named unit-test support and dispatch tests around the new app-data bootstrap naming

Exit criteria:
- production app code uses the app-owned data container consistently
- registry-specific install/reset naming is gone from production and primary test code

### Slice 4. Model Truth Cleanup
Completed 2026-03-30.

Goals:
- remove misleading temporary model placement
- remove hidden persistence access from model extensions

Expected work:
- delete the `Temp Models` folder
- move `Route.init(from:...)` next to route serialization/persistence helpers
- move route-waypoint-to-location-detail loading next to route-detail or `LocationDetail` helpers
- remove storage-backed `ReferenceEntity` model extensions and make callers resolve data explicitly before using pure presentation helpers
- remove alias residue such as the app-side `Path` shim

Exit criteria:
- no `Temp Models` directory
- no production model extension performs storage access

### Slice 5. Backend Containment Cleanup
Completed 2026-03-30.

Goals:
- finish moving backend-specific helpers out of app-owned data/model code
- keep Realm containment explicit and narrow

Expected work:
- move or delete app-owned backend-type extensions such as `GDASpatialDataResultEntity+Distance.swift`
- audit remaining app-owned `import SoundscapeIOSRealm` and `#if !canImport(SoundscapeIOSRealm)` paths in data/model code
- keep `Route+Realm.swift` only if delayed-upgrade runtime behavior still requires it, and make that role explicit
- update `AGENTS.md`, artifacts, and boundary-check expectations for the renamed files and reduced app-owned Realm touchpoints

Exit criteria:
- backend-specific helpers are backend-local or gone
- app-owned production data/model code no longer reads as mixed app/backend code

## Validation
At stable slice checkpoints:
- `swift test --package-path apps/common -q`
- `swift test --package-path apps/ios -q`
- `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`
- `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`
- `bash apps/ios/Scripts/ci/run_local_ios_build_test.sh --build-only --output quiet`

Focused scenarios to keep covered:
- marker CRUD and route CRUD/reversal
- marker-in-route propagation
- route and marker cloud import/export
- cached-address backup/restore
- route-detail waypoint hydration
- `ReferenceEntity` name/address/display formatting with explicitly resolved POIs
- preview/navigation flows without hidden model lookups

## Progress Updates
- 2026-03-30: replaced the active modularization plan with the final readability cleanup plan.
- 2026-03-30: completed the app-data-container cutover by introducing `AppDataServices`, moving installed data-service ownership onto `AppContext`, renaming the production bootstrap symbols to `RealmAppDataBootstrap`, and converting production app callers from the old storage-registry seam to `AppContext.shared.dataServices`.
- 2026-03-30: completed the primary caller-conversion slice by moving the registry-shaped install/reset usage in the main app and test-support surfaces onto `AppContext`-owned data services, leaving the compatibility registry shim with no production callers and no primary test bootstrap role.
- 2026-03-30: completed the model-truth slice by moving `Route`, `ReferenceEntity`, and route-waypoint helpers into truthful serialization/extension/UI homes, deleting the app-side `Path` alias, and removing the `Temp Models` project structure.
- 2026-03-30: completed the backend-containment slice by renaming the runtime bootstrap file to `RealmAppDataBootstrap.swift`, deleting the redundant app-owned `GDASpatialDataResultEntity+Distance.swift` compatibility file, and aligning the package/checker/docs surfaces with the reduced app-owned Realm touchpoints.
- 2026-03-30: removed the final storage-registry compatibility shim, renamed the app data wrapper types to bare noun surfaces, and rewrote the remaining tests to stop installing mock app data services.

## Next Steps
1. Treat further data-layer simplification as follow-on work, not part of this completed readability-cleanup plan.
2. Keep `AppDataServices` concrete and direct; do not reintroduce a static registry compatibility layer.
