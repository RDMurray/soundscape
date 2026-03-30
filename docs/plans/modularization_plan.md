<!-- Copyright (c) Soundscape Community Contributers. -->

# Data Layer Directness Cleanup Plan

Last updated: 2026-03-30

## Summary
The GRDB cutover is complete. Production route, reference, POI, graph-read, and cache-maintenance defaults install through GRDB-backed services, and Realm is no longer part of the live production cache path.

The remaining work is simplification:
- remove the production protocol / service-locator layers that only existed to preserve multi-backend flexibility
- make the active data path read as one concrete GRDB-backed app surface instead of a registry of existential services plus resolver closures
- simplify previews so they do not need database-shaped bootstrap or fake storage stacks
- keep Realm contained to the long-lived migration/import/runtime boundary without implying near-term deletion

This document is the source of truth for the remaining cleanup sequence, end-state rules, validation strategy, and current status.

## Scope
In scope:
- removing production protocol / adapter / registry indirection that no longer improves the architecture
- simplifying graph/cache reads so the source of truth is obvious to human readers
- deleting preview-only fake storage infrastructure and replacing it with lightweight fixtures
- collapsing duplicate app-facing model behavior left behind by the migration
- shrinking dead Realm-era helpers while keeping long-lived migration/import/runtime code in place

Out of scope:
- Android work
- unrelated UI redesign
- broad feature refactors outside the data-layer cleanup
- full Realm deletion

## Current Status
Current assessment as of 2026-03-29:
- direct GRDB is the production storage path
- `SSGRDB` is the shared home for the portable GRDB storage logic
- the main remaining readability problem is app-surface architecture debt:
  - production app code still goes through `StorageServiceRegistry`, but both the app-facing surface and install/bootstrap now use app-owned callback bundles inside one installed concrete-services bundle instead of existential services
  - `SoundscapeIOSData` no longer carries a package-side storage protocol layer; it is back to bridge/value types while the concrete app registry owns composition
  - graph/cache reads now have an explicit registry lookup composition point, a dedicated graph-read type, a dedicated cache-read helper, and an explicit sync resolved-spatial surface; the mirror itself is still long-lived containment debt
  - production route/reference/POI/bootstrap and isolated backend tests now wire concrete collaborators explicitly, and the registry wrapper surfaces no longer carry test-only backend-type metadata
- Realm remains intentional long-lived containment debt:
  - keep the migration/import/runtime boundary
  - do not schedule deletion here
  - default expectation is containment and opportunistic shrinkage

## Cleanup Rules
1. Keep `apps/common` platform-agnostic. `SSGRDB` stays portable and uses shared-domain / `SSGeo` payloads rather than Apple UI frameworks.
2. Do not add new production dependencies on Realm object models, app-owned alias hubs, or backend-only convenience wrappers.
3. Do not preserve production protocol / service-locator layers just to make the cleanup feel incremental. The default expectation is direct concrete app wiring.
4. Previews must not require a database, cache mirror, or fake storage bootstrap when a static fixture can exercise the UI instead.
5. Keep slices medium-to-large and coherent. Avoid one-helper churn, but do not mix unrelated cleanup just to make a slice look bigger.
6. Update this plan in the same change as each implementation slice.
7. Commit after each completed slice.

## Cleanup Sequence
### Slice 1. Plan Rewrite
Completed 2026-03-29.

Goals:
- replace the previous post-cutover plan with a simpler directness plan
- lock the end-state rules before more cleanup lands

Exit criteria:
- this document describes the simplification phase rather than the migration phase
- Realm retention is explicit and non-ambiguous
- preview simplification is part of the plan, not a side note

### Slice 2. Zero-DB Preview Simplification
Completed 2026-03-29.

Goals:
- remove preview-time fake storage/bootstrap from the data layer
- keep only lightweight static preview fixtures and design-time models

Expected work:
- delete `RealmPreviewSamples` and the fake preview storage/cache types in `Samplable.swift`
- replace preview call sites that bootstrap storage with static fixture-backed previews
- remove heavyweight list/screen previews when they only exist by recreating runtime data infrastructure

Exit criteria:
- previews no longer install storage defaults or depend on preview-only database-shaped services
- the data layer no longer carries preview pseudo-backends

### Slice 3. Concrete App Data Surface
Completed 2026-03-29.

Goals:
- replace the production storage-service protocol boundary with one concrete app-owned container
- make app call sites read as direct GRDB-backed data access rather than existential service lookup

Expected work:
- wrap the existing protocol-backed services behind concrete registry entrypoints
- keep preview/test substitution and Realm bootstrap on the installation side instead of shaping app callers around it
- preserve existing call-site spelling where that avoids broad churn during the transition

Exit criteria:
- production app code no longer depends on `any RouteStorageService`, `any ReferenceStorageService`, `any PointOfInterestStorageService`, `any SpatialGraphReadService`, or `any SpatialCacheMaintenanceService`
- the active app-facing data path is concrete and easy to follow even if package-side protocols still exist underneath

### Slice 4. Graph/Cache Single-Path Cleanup
Completed 2026-03-29.

Goals:
- make the graph/cache read path obvious
- keep the frozen GRDB mirror internal while it still exists

Expected work:
- give graph reads their own concrete type/file instead of hiding them inside unrelated service files
- remove production fallback plumbing from `GRDBSpatialCacheMaintenanceService`
- move loaded-context vs persistent-fallback selection behind one explicit composition point

Exit criteria:
- one documented source-of-truth path exists for POIs, roads, intersections, and tile snapshots
- the mirror remains implementation detail rather than caller-facing architecture

### Slice 5. Concrete Route / Reference / POI Dependency Cleanup
Completed 2026-03-29.

Goals:
- make data-layer dependencies visible from bootstrap instead of being created ad hoc inside methods
- keep portable GRDB logic in `SSGRDB` and app/runtime side effects in thin iOS wrappers

Expected work:
- stop constructing route/reference/cache collaborators inside service methods
- wire concrete collaborators once at bootstrap
- trim helper methods that only exist to bounce between services

Exit criteria:
- route/reference/POI components have explicit dependencies and smaller reason-to-change boundaries

### Slice 6. Shared-Model And App-Helper Consolidation
Completed 2026-03-29.

Goals:
- delete leftover alias/extension duplication from the migration
- keep app-facing model behavior in one obvious home

Expected work:
- remove app-side alias files for shared domain types when they only re-export `Route` / `RouteWaypoint`
- consolidate `ReferenceEntity` display/address/distance helpers into one app-owned extension home
- remove duplicate behavior from Realm object or containment files when it is no longer needed there

Exit criteria:
- shared data models have one obvious home
- app-facing convenience behavior is no longer duplicated across app and Realm containment code

### Slice 7. Residual Realm Containment Trim
Completed 2026-03-29.

Goals:
- remove dead Realm-era helpers revealed by the earlier slices
- keep Realm long-lived but narrow

Expected work:
- delete dead bridge-era helpers and mutation/query leftovers whose last callers are gone
- keep importer/runtime containment code explicit and non-expanding
- leave future importer isolation or Realm retirement to a separate plan

Exit criteria:
- remaining Realm code is smaller and clearly importer/runtime-scoped
- this plan does not imply or schedule full Realm deletion

### Slice 8. Install-Time Protocol Seam Removal
Completed 2026-03-29.

Goals:
- remove the last package-side storage-service protocols now that the registry stores only callback bundles
- keep production bootstrap and test bridge wiring concrete and local

Expected work:
- delete the storage-service protocol definitions from `SoundscapeIOSData`
- make `StorageServiceRegistry.install(...)` accept concrete storage wrapper bundles directly
- move any remaining test bridge adaptation into unit-test support instead of package interfaces

Exit criteria:
- `SoundscapeIOSData` no longer defines `RouteStorageService`, `ReferenceStorageService`, `PointOfInterestStorageService`, `SpatialGraphReadService`, or `SpatialCacheMaintenanceService`
- production and test installation both use explicit `StorageServiceRegistry` wrapper values rather than a leftover protocol seam

### Slice 9. Cache Read Surface Split
Completed 2026-03-29.

Goals:
- separate mirror-backed cache reads from tile/file lifecycle maintenance
- make higher-level services depend on a read-focused cache helper instead of a write/maintenance type

Expected work:
- add a dedicated `GRDBSpatialCacheReadService` for mirror-backed POI/road/intersection/tile/address reads
- update graph/POI/reference/address services and bootstrap wiring to use the read helper for queries
- leave tile fetch status, cache file clearing, tile storage, tracked tiles, refresh, and expiry on `GRDBSpatialCacheMaintenanceService`

Exit criteria:
- higher-level graph/POI/reference/address services no longer depend on the maintenance service for cache reads
- the remaining maintenance surface is visibly about cache lifecycle work rather than mixed read/write responsibilities

### Slice 10. Explicit Isolated GRDB Wiring
Completed 2026-03-29.

Goals:
- remove the remaining hidden cross-service fallback construction from isolated GRDB service initializers
- make backend tests and bootstrap follow the same explicit wiring story

Expected work:
- require explicit collaborator closures on route/reference services and explicit cache-read injection on graph reads
- move isolated test wiring into small backend-test helpers rather than leaving convenience magic in production constructors
- keep point-of-interest/address convenience initializers only where they derive directly from the same cache inputs instead of building a second service graph

Exit criteria:
- route/reference/graph GRDB services no longer construct other services internally when dependencies are omitted
- bootstrap and isolated backend tests both compose the same explicit collaborator graph

### Slice 11. Explicit Cache-Helper Composition
Completed 2026-03-30.

Goals:
- remove the remaining convenience constructors that still hid cache-read/address-helper composition
- make POI/address services follow the same explicit dependency story as the rest of the backend

Expected work:
- remove `cacheService`-only convenience construction from `GRDBEstimatedAddressService` and `GRDBPointOfInterestStorageService`
- wire `cacheReadService`, `cacheService`, and `estimatedAddressService` explicitly in bootstrap, unit-test support, and backend package tests
- keep the live reverse-geocode function reusable without preserving the old implicit constructor graph

Exit criteria:
- POI/address backend services no longer build their collaborator graph from a single convenience initializer
- production/bootstrap and tests use the same explicit cache-read plus estimated-address composition

### Slice 12. Explicit Resolved-Spatial Surface
Completed 2026-03-30.

Goals:
- replace the registry's special-case sync lookup helpers with one explicit resolved-spatial surface
- keep loaded `SpatialDataContext` fallback behavior without leaving it scattered across the registry enum

Expected work:
- replace `StorageResolvedSpatialLookup` plus `resolvedPointOfInterest` / `resolvedIntersections` / `resolvedRoads` with a single `StorageResolvedSpatialData` bundle
- update bootstrap, unit-test installation, and the remaining sync app call sites to use that explicit surface
- keep `StorageServiceRegistry` focused on exposing installed data surfaces rather than embedding extra helper logic

Exit criteria:
- sync POI/intersection/road fallback reads route through `StorageServiceRegistry.resolvedSpatialData`
- the registry no longer carries special-case static resolved-lookup helper methods

### Slice 13. Drop Wrapper Type Introspection
Completed 2026-03-30.

Goals:
- remove backend-type inspection metadata from the app-owned registry wrapper surfaces
- keep the production API about operations, not test-only implementation identity

Expected work:
- delete `backingServiceType` storage from the route/reference/POI/graph/cache wrapper values
- remove bootstrap/test construction parameters that only existed to populate that metadata
- drop the unit tests that only asserted wrapper type identity instead of behavior

Exit criteria:
- registry wrapper values no longer carry backend-type metadata
- bootstrap and unit-test support construct wrappers from operations only

### Slice 14. Collapse Installed Registry State
Completed 2026-03-30.

Goals:
- reduce the registry's remaining internal service-locator shape
- keep installation and retrieval centered on one installed concrete-services bundle instead of split state plus extra convenience helpers

Expected work:
- replace the split installed cache/defaults storage with one installed-services container
- rename `installDefaults(...)` to `install(...)` so the registry reads like active composition rather than fallback defaults
- remove registry convenience that only wraps `routes.createReversedRoute(...)`

Exit criteria:
- `StorageServiceRegistry` stores one installed concrete-services bundle internally
- route reversal goes through `StorageServiceRegistry.routes` directly rather than another registry helper

## Validation Strategy
Default validation while Realm remains in the tree:
- `bash apps/common/Scripts/check_forbidden_imports.sh`
- `swift test --package-path apps/common -q`
- `swift test --package-path apps/ios -q`
- `swift build --package-path apps/common --target SSGRDB`
- `swift build --package-path apps/ios --target SoundscapeIOSRealm`
- `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`
- `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`

Use them selectively:
- docs-only slice: no code validation
- preview simplification: targeted package / app validation only
- concrete app-surface cleanup: package tests, boundary checks, and targeted modularization validation
- graph/cache or service cleanup: package tests, boundary checks, and targeted modularization validation

## Progress Updates
- 2026-03-24 to 2026-03-28: completed the direct GRDB cutover, shared `SSGRDB` extraction, and production contract-bridge removal while keeping Realm as migration/import/runtime containment.
- 2026-03-29: replaced the previous post-cutover plan with this directness cleanup plan and made preview simplification a first-class cleanup target.
- 2026-03-29: completed the zero-database preview cleanup by deleting preview-only fake storage bootstrap and replacing the affected preview call sites with lighter fixture-backed previews or by removing heavyweight previews that recreated runtime data infrastructure.
- 2026-03-29: completed the concrete app data-surface slice by changing `StorageServiceRegistry` to expose concrete route/reference/POI/graph/cache entrypoints while keeping protocol-backed installation seams underneath for tests and Realm bootstrap.
- 2026-03-29: completed the graph/cache cleanup slice by moving `GRDBSpatialGraphReadService` into its own file, grouping registry fallback lookups into one explicit spatial-lookup object, and deleting the dead fallback-backend behavior from `GRDBSpatialCacheMaintenanceService`.
- 2026-03-29: completed the route/reference/POI dependency cleanup slice by moving waypoint-reference persistence onto `GRDBReferenceStorageService`, wiring route/reference collaborator closures once in the Realm bootstrap, and removing the remaining production method-local route/reference/cache service construction.
- 2026-03-29: completed Slice 6 by moving shared `ReferenceEntity` presentation/distance logic into `SoundscapeIOSData`, deleting the duplicate `ReferenceEntity` extension from `RealmReferenceEntity.swift`, removing the app-local `Route` / `RouteWaypoint` re-export aliases, and importing `SSDataDomain` directly at the remaining app and test call sites that still used those shared domain types.
- 2026-03-29: completed Slice 7 by moving the old `Route+Realm` compatibility surface out of production and into `UnitTests/Support`, leaving only a narrow runtime waypoint-refresh helper in the backend file, and by moving the remaining sync `RealmReferenceEntity` compatibility APIs into `UnitTests/Support/RealmReferenceEntityCompatibility.swift` so the production Realm file now keeps only the Realm object/model surface plus presentation conveniences.
- 2026-03-29: completed a follow-on app-surface cleanup after Slice 7 by changing `StorageServiceRegistry` to capture callback bundles instead of storing `any ...Service` existentials internally, leaving the package-side storage protocols only at the install/bootstrap seam for now.
- 2026-03-29: completed Slice 8 by deleting the package-side storage-service protocols from `SoundscapeIOSData`, changing `StorageServiceRegistry.install(...)` to accept concrete wrapper bundles directly, and moving the remaining test-bridge adaptation into unit-test support helpers.
- 2026-03-29: completed Slice 9 by introducing `GRDBSpatialCacheReadService`, moving mirror-backed POI/road/intersection/tile/address reads onto that dedicated helper, and leaving `GRDBSpatialCacheMaintenanceService` focused on cache lifecycle and write-side responsibilities.
- 2026-03-29: completed Slice 10 by removing hidden cross-service fallback construction from `GRDBRouteStorageService`, `GRDBReferenceStorageService`, and `GRDBSpatialGraphReadService`, wiring those collaborators explicitly in production bootstrap and unit-test support, and adding a small backend-test helper so isolated package tests build the same explicit local service graph.
- 2026-03-30: completed Slice 11 by removing the remaining `cacheService`-only convenience construction from `GRDBEstimatedAddressService` and `GRDBPointOfInterestStorageService`, wiring cache-read/address helpers explicitly in production bootstrap and unit-test support, and updating the backend package tests to construct the same explicit cache-only service graph.
- 2026-03-30: completed Slice 12 by replacing the registry's ad hoc `resolvedPointOfInterest` / `resolvedIntersections` / `resolvedRoads` helpers with an explicit `StorageResolvedSpatialData` surface, moving the loaded-context fallback behavior into installed composition, and updating the remaining sync app/test call sites to use that bundle directly.
- 2026-03-30: completed Slice 13 by deleting `backingServiceType` metadata from the registry wrapper values, removing the corresponding bootstrap and test wiring parameters, and dropping the unit-test assertions that only inspected backend type identity.
- 2026-03-30: completed Slice 14 by collapsing the registry's split installed state into one installed concrete-services bundle, renaming `installDefaults(...)` to `install(...)`, and removing the extra registry helper that only wrapped route reversal.

## Next Steps
1. Reassess whether `StorageServiceRegistry` itself should stay as the app-wide composition surface or shrink further into a smaller concrete app data container.
2. Decide whether the next simplification slice should target `StorageServiceRegistry` global installation or the remaining app-owned sync convenience extensions that still depend on it.
3. Keep the unrelated `MarkerParameters+POISerialization.swift` build failure as a separate fix unless common-module work is explicitly in scope.

## Assumptions
- The active work continues on the current `modular` branch.
- One GRDB database remains the default unless new runtime evidence justifies a split.
- App-owned stores/loaders remain the UI observation boundary.
- Realm transitional code stays for a long time; this plan contains and cleans it but does not schedule deletion.
