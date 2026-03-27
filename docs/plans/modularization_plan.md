<!-- Copyright (c) Soundscape Community Contributers. -->

# GRDB Migration Plan

Last updated: 2026-03-27

## Summary
Replace the current Realm-backed storage path with a direct GRDB-backed storage implementation without making app, feature, or serialization code database-API-shaped.

The target end state is:
- A single GRDB database is the default source of truth for durable user data and rebuildable cache data unless runtime evidence later justifies splitting it.
- Shared public surfaces stay domain/value/service oriented rather than exposing Realm objects, GRDB records, rows, or query builders.
- App-owned stores/loaders remain the default UI observation boundary.
- The current app-facing Realm model aliases and `DataContractRegistry.spatialData` ingress are retired from production feature code.
- Realm is kept only for the one-time user-data migration/import path during rollout and is otherwise removable once upgrade coverage is sufficient.
- The current GRDB cache mirror stays transitional only. No new live Realm-to-GRDB mirror or read-through backfill layer is part of the destination architecture.

This document is the durable source of truth for the migration target, execution order, validation expectations, and current status.

## Scope
In scope:
- Replacing the Realm-backed storage path with GRDB-backed shared storage
- Shared storage/repository/service design for routes, references, POIs, tiles/cache, and maintenance flows
- Retiring app-facing Realm model usage and the `DataContractRegistry.spatialData` ingress
- Preserving domain/value-first app surfaces for feature logic, sharing, import/export, and serialization

Out of scope:
- Android implementation work
- UI redesign unrelated to storage migration
- New abstraction families that merely re-skin database APIs
- Preserving Realm live-object semantics as a design goal

## Current Status
Current assessment as of 2026-03-27:
- The migration is still on track, and the direct-cutover strategy is holding: the app-facing boundary remains `StorageServiceRegistry` plus the package-owned `SoundscapeIOSData` service protocols.
- Slice 3 is complete. Production cache/runtime flows now use GRDB-only cache value transport, and Realm is no longer part of the live cache path or cache-file lifecycle.
- A single GRDB durable-data store now exists in backend infrastructure, bootstrap imports Realm routes plus reference entities into it exactly once, and the production route/reference defaults now require that direct GRDB store.
- Production app launch now installs direct GRDB-backed `StorageServiceRegistry` defaults without first installing `DataContractRegistry`, and preview samples now bootstrap the same service-oriented surface instead of the contract-backed default installer.
- The shipped contract bridge is now gone from production code: `DataContractRegistry`, `CompositeSpatialDataContract`, `GRDBSpatialReadContract`, and the Realm-backed write adapters now live under `apps/ios/UnitTests/Support`, the app target no longer owns them, and the `SoundscapeIOSRealm` package no longer ships them.
- Realm’s intended steady-state role during rollout is only that one-time user-data migration/import path. The remaining Realm graph/query helpers and contract bridge are temporary containment debt on the way to removal, not part of the target architecture.
- Production route, reference, POI, and graph-read storage defaults now install through direct GRDB-backed services, and the contract-backed services remain only as test scaffolding on the `UnitTests` side.
- Production estimated-address reads now route through a shared `GRDBEstimatedAddressService` that stores/reuses direct GRDB cache rows instead of calling the old `SpatialDataCache` reverse-geocoder fallback.
- Cached-address backup/restore now seeds the direct GRDB cache tables from the production `GRDBReferenceStorageService` path, while the old contract-backed restore helper survives only in `UnitTests` support.
- Cached-address lookup/read flows now read only from the direct GRDB cache tables as well; the old Realm cached-address backfill/read-through path has been removed because that cache state is disposable migration debt rather than durable user data.
- Cached-address backup/read utility flows now hang off `StorageServiceRegistry.references` rather than the shared storage-contract family.
- The graph/cache fallback surface is narrowing as well: tracked-tile, road, intersection, and tile-snapshot reads now prefer direct GRDB user-data or mirrored GRDB cache payloads instead of backfilling those graph reads from legacy Realm `TileData`.
- Tile metadata/body compatibility is shrinking too: cache status, ETag, and raw tile-body reads now report only mirrored GRDB state instead of silently seeding from legacy Realm cache tiles.
- Production cache maintenance defaults now go straight to the GRDB cache tables as well: `GRDBSpatialCacheMaintenanceService` no longer opts into the Realm cache wrapper by default, and the now-dead `RealmSpatialCacheMaintenanceService` wrapper has been deleted.
- The old centralized sync graph compatibility bridge is gone, and there are no remaining app-owned direct `StorageServiceRegistry.spatialGraph` call sites. App-owned reads should continue to prefer `StorageServiceRegistry.spatialGraphRead` and app-owned cached snapshot assembly.
- The current cache-side GRDB mirror remains transitional and should be treated as frozen migration debt, not the destination architecture. New GRDB work should go into direct cache/query services in the single GRDB store rather than adding more Realm fallback or backfill behavior.
- The runtime cache shell is now gone from production and unit tests: `SpatialDataCacheRuntime`, `SpatialDataCache`, the provider/geocoder registration layer, and `RealmSpatialGraphResolver` have been deleted after rerouting the last sync fallback helpers to snapshot-first plus direct `GRDBSpatialCacheMaintenanceService` lookups.
- The remaining migration debt is now concentrated in one rollout-gated area: the one-time Realm user-data importer plus the temporary test-side compatibility seam that still exercises it.
- The current checkpoint is green on `bash apps/ios/Scripts/ci/check_data_contract_boundaries.sh`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`, and `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`.

## Transition Inventory
The remaining production Realm-shaped surfaces are now concentrated in two buckets, both of them scheduled to shrink toward importer-only Realm usage and then deletion.

### 1. Direct-cutover foundation already in place
- single GRDB durable-data store
- one-time Realm user-data importer for routes and reference entities
- bootstrap integration that prepares the GRDB store before installing service defaults
- production route/reference/POI storage defaults installed through GRDB-backed services

This bucket should grow only in the direction of direct GRDB services. Do not add a second contract bridge or a second live mirror around it. The long-term goal is for Realm to remain only inside this one-time importer path until even that compatibility code can be removed.

### 2. Transitional cache mirror and backend-shaped compatibility seams
- `apps/ios/GuideDogs/Code/Data/Infrastructure/Realm/GRDBSpatialCacheMaintenanceService.swift`
- `apps/ios/GuideDogs/Code/Data/Models/Temp Models/ReferenceEntity.swift`
- backend-shaped convenience/casting helpers still tied to Realm infrastructure
- legacy `TileData`-shaped compatibility types that survive only as non-Realm test/support payloads

This bucket is removal work, not growth work. The mirror should not be expanded as part of the direct-cutover plan, and nothing in it should become a long-lived substitute for the rollout-gated importer-removal end state.

### Replacement matrix
| Current surface | Current role | End-state replacement | Immediate action |
| --- | --- | --- | --- |
| single GRDB durable-data store plus one-time importer | direct-cutover foundation for user-owned data | the permanent GRDB storage backend, with Realm left only in the importer path until final removal | keep building on this, not on the live mirror |
| `ReferenceEntity` alias hub and backend-shaped convenience helpers | residual app-facing Realm compatibility surface | app-owned value/presentation wrappers over protocol-backed services | continue shrinking without reintroducing cache/file-level Realm behavior |

## Architecture Target
### Core direction
- Keep `apps/common` as the shared cross-platform area for portable domain models, helper logic, storage-facing values, and shared storage implementations that genuinely belong there.
- Keep feature/business logic, serialization logic, and runtime behavior expressed in domain values and intent-oriented service APIs.
- Keep app-owned stores/loaders as the default UI observation surface. They may use GRDB-backed observation internally, but views should not bind directly to backend rows/records by default.

### Shared storage shape
Shared storage APIs should be organized around app intents, not backend primitives. Expected slices:
- route read/write/observe flows
- reference entity / marker read-write flows
- POI lookup and materialization flows
- tile/cache/spatial query read flows
- maintenance, cleanup, migration, and repair flows
- backup/restore and cloud import/export support

Shared public APIs should return:
- domain values
- explicit projection/read-model values
- narrowly scoped service results

Shared public APIs should not return:
- Realm objects
- GRDB records or rows
- database-specific observation tokens/types as the default caller surface

### iOS boundary target
- Retire `DataContractRegistry.spatialData` from production feature code in the final state.
- Retire the app-owned Realm alias/runtime hub in `Data/Models/Temp Models/ReferenceEntity.swift` as part of removing app-facing backend types.
- Keep iOS-specific presentation/runtime wrappers in `apps/ios` when they genuinely depend on Apple frameworks or app runtime concerns.
- Allow transitional adapters only when they speed migration and are explicitly scheduled for removal.

## Migration Rules
1. Do not add new non-infrastructure production dependencies on Realm object models, `SpatialDataCacheRuntime`, or app-owned Realm alias shims.
2. Do not expose GRDB records, rows, or query builders as the shared language of features, behaviors, serialization, or import/export.
3. Prefer domain/value/service surfaces over compatibility layers that merely re-skin a database API.
4. Keep `apps/common/Sources` free of Apple UI/platform framework imports.
5. Keep current Realm validation/boundary scripts in use while Realm remains in the tree, but do not treat the present Realm package boundary as the end-state architecture.
6. Any temporary compatibility seam introduced during migration must be explicitly deprecated and removed before completion.
7. Do not add new non-importer product responsibilities to Realm. If a change touches Realm code, the default expectation is that it narrows or deletes the Realm surface.
8. A full UI-wide async rewrite is not a prerequisite for the GRDB swap. Use async first where it improves main-actor safety or removes the deprecated sync graph seam, but allow pragmatic synchronous service surfaces during the backend replacement where that keeps the migration moving.

## Implementation Sequence
### 1. Remove the shipped contract bridge and Realm-backed write compatibility
- Keep the existing `SoundscapeIOSData` protocols and `StorageServiceRegistry` surface unchanged.
- Stop production bootstrap from installing the contract-backed `DataContractRegistry` defaults now that feature code already uses `StorageServiceRegistry`.
- Remove the shipped contract bridge (`DataContractRegistry`, `CompositeSpatialDataContract`, `GRDBSpatialReadContract`, `RealmSpatialWriteContract`, and contract-backed default installers) from production code.
- Rework previews/tests that still rely on the contract bridge so any remaining composite contract fixtures live only under test targets instead of the app target.
- Remove the old Realm-backed route/reference write helpers that become dead once the shipped contract bridge is gone, keeping only importer-required Realm object mapping.

### 2. Delete the runtime cache shell and Realm-branded resolver shims
- Replace the remaining sync POI/road/intersection fallback helpers with snapshot-first, GRDB-cache-second lookups without introducing a UI-wide async rewrite.
- Delete `SpatialDataCacheRuntime`, `SpatialDataCache`, the provider/geocoder registration layer, and the `RealmSpatialGraphResolver` shim after routing their remaining responsibilities to GRDB-backed services.
- Keep `SpatialDataContext` and `OSMServiceModel` on `StorageServiceRegistry.spatialCache`; do not add another compatibility wrapper around that service.
- After this step, runtime feature code should resolve sync graph/cache lookups through loaded snapshots or direct GRDB cache services only.

### 3. Finish importer-only Realm containment
- Replace the remaining Realm cache-object reification inside the GRDB cache service with plain value/codable snapshot types rather than `TileData`/Realm object transport.
- Remove cache-specific Realm config, cache-file rotation, and cache migration logic once no runtime path depends on the old cache files.
- Trim the remaining Realm footprint to the one-time user-data importer path plus its database configuration and migration support.
- Treat full importer deletion as a separate rollout-gated cleanup after the migration slices are complete.

## Validation Strategy
During migration:
- Keep using current modularization checks while Realm remains in the tree:
  - `bash apps/common/Scripts/check_forbidden_imports.sh`
  - `swift test --package-path apps/common -q`
  - `swift test --package-path apps/ios -q`
  - `swift build --package-path apps/ios --target SoundscapeIOSRealm`
  - `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`
  - `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`
- Use validation selectively. Do not require the full app or the full test suite to be green between every intermediate migration slice if a larger cutover is still in flight.
- Prefer the smallest check set that meaningfully reduces risk for the current slice.
- Before handoff, review, or a major stable checkpoint, restore a working state and run the broader validation appropriate to the changed boundary.
- If a slice intentionally leaves transient breakage behind, record that clearly in the plan update so the next step starts from an explicit recovery point.
- End each completed plan slice with a commit after the plan update and appropriate validation. Do not leave multiple completed slices uncommitted in the worktree.
- Add GRDB-backed test coverage as new shared storage slices land.

Required parity coverage:
- route add/update/delete flows and first-waypoint behavior
- reference entity CRUD and temporary destination semantics
- marker selection and “new” state behavior
- cached-address backup/restore and formatting behavior
- route/marker sharing and cloud serialization payload assembly
- POI lookup/materialization behavior
- tile/cache refresh, expiration, and tracked-tile behavior
- nearby/search/reverse-geocoder/spatial-view read behavior
- UI/store update behavior for marker, route, and detail flows

## Acceptance Criteria
The migration is complete when all of the following are true:
- no production feature code depends on Realm object models
- no production feature code depends on `DataContractRegistry.spatialData`
- app-facing shared/public storage surfaces are domain/value/service oriented rather than GRDB-record oriented
- app-owned stores/loaders are the default UI observation boundary
- Realm-specific infrastructure can be removed without rewriting feature/business logic
- this plan remains sufficient to explain the architecture, execution order, validation expectations, and end state without relying on a second “north star” document

## Progress Updates
- 2026-03-24: Reframed the migration around a direct GRDB-backed shared-storage architecture and set this document as the execution source of truth.
- 2026-03-25: Stabilized the package-owned service boundary in `SoundscapeIOSData`, introduced the graph/cache protocol surface, and moved app-owned spatial-view assembly to `SpatialDataTileSnapshot` plus app-owned cached data instead of direct sync graph queries.
- 2026-03-25 to 2026-03-26: Established the single GRDB user-data store plus one-time Realm importer, then switched production route/reference defaults to direct GRDB-backed services without changing the app-facing protocol surface.
- 2026-03-26: Removed the centralized sync graph compatibility seam and the registry-level route/reference fallback branch, leaving graph/query work concentrated behind `RealmSpatialReadContract` and the cache mirror while the direct user-data cutover moved forward.
- 2026-03-26 to 2026-03-27: Replaced the old Realm reference-query helper and rewired nearby-marker, generic-location, reference, and route reads to prefer the direct GRDB store across `RealmSpatialReadContract`, `SpatialDataCacheRuntime`, and the remaining synchronous compatibility helpers.
- 2026-03-27: Deleted the obsolete Realm route/reference service wrappers plus `RealmReferenceQueryService`, tightened the backend-candidate inventory/docs around the smaller remaining Realm surface, and kept new work inside the direct GRDB services rather than reviving fallback branches.
- 2026-03-27: Mirrored the remaining contract-backed route/reference mutations into GRDB, rewired the remaining synchronous route lookup/list helpers to GRDB, and added regression coverage proving that route add/update/delete, route lookup, and route list sorting no longer depend on Realm-backed route queries in production.
- 2026-03-27: Moved POI-selection metadata writes behind `GRDBSpatialCacheMaintenanceService.persistPointOfInterestSelectionDate(...)`, leaving the old `SpatialDataCache` entrypoint as compatibility glue instead of the production write path.
- 2026-03-27: Replaced the production realm-default `PointOfInterestStorageService` with a direct `GRDBPointOfInterestStorageService`, added backend coverage for mirror-backed POI lookup/recents/materialization, and refreshed the backend-candidate inventory/docs/checker to the current `24`-file backend set.
- 2026-03-27: Replaced the production realm-default `SpatialGraphReadService` with a direct `GRDBSpatialGraphReadService`, keeping nearby-marker/generic-location reads on the direct user-data store and tile/road/intersection reads on the GRDB cache service instead of routing default app graph reads through `RealmSpatialReadContract`.
- 2026-03-27: Removed the Realm cache write-through from POI materialization by returning transient `GDASpatialDataResultEntity` values when a direct/mirrored lookup misses, so production and contract-backed materialization no longer seed fallback cache state just to deserialize `LocationParameters`.
- 2026-03-27: Added `GRDBEstimatedAddressService` plus a direct `estimated_address_cache` table, rewired both `GRDBPointOfInterestStorageService` and `RealmSpatialReadContract` to reuse that GRDB cache instead of `SpatialDataCache.fetchEstimatedAddress(...)`, and refreshed the backend-candidate inventory/docs/checker to the current `25`-file backend set.
- 2026-03-27: Moved cached-address restore onto direct GRDB cache writes in both `GRDBReferenceStorageService` and `RealmSpatialMaintenanceWriteContract`, and pointed the remaining `SpatialDataCacheRuntime.fetchEstimatedAddress(...)` default seam at `GRDBEstimatedAddressService` so the old `SpatialDataCache` address geocoder path no longer sits on the default runtime flow.
- 2026-03-27: Removed the remaining Realm cached-address backfill/read-through path from `SpatialDataCache` and `GRDBSpatialCacheMaintenanceService`, leaving cached-address lookup plus backup/restore on the direct GRDB cache tables only while the broader tile/road/intersection fallback removal is still in flight.
- 2026-03-27: Removed `estimatedAddress(...)` and `materializePointOfInterest(...)` from the shared storage-contract family plus `DataContractRegistry.spatialData`, rewired the contract-backed POI service to explicit resolvers, and kept production/app utility callers on `StorageServiceRegistry.pointsOfInterest`.
- 2026-03-27: Removed cached-address backup/read helpers from the shared storage-contract family plus `DataContractRegistry.spatialData`, rewired the contract-backed reference service to explicit cached-address resolvers, and kept production/app utility callers on `StorageServiceRegistry.references`.
- 2026-03-27: Removed the remaining production-facing `SpatialDataContract` convenience entrypoints from route/graph helpers, leaving the aggregate contract increasingly confined to bootstrap/test compatibility while app/runtime code stays on explicit read/write/service seams.
- 2026-03-27: Removed the remaining `SpatialDataCache` route fallback returns from `RealmSpatialReadContract`, so contract-backed route reads now depend on the prepared GRDB user-data store instead of silently reviving Realm route state on error.
- 2026-03-27: Removed the remaining synchronous route-maintenance `SpatialDataCache` fallback from `Route+Realm`, so legacy route deletion and first-waypoint refresh helpers now require the GRDB user-data store instead of reviving Realm route lists on failure.
- 2026-03-27: Removed the leftover Realm-backed sync route query fallbacks and dead reverse-route naming helper from `Route+Realm`, leaving those compatibility helpers on direct GRDB route reads only.
- 2026-03-27: Repointed the last sync route first-waypoint coordinate helper in `RealmRoute.swift` at the GRDB user-data store, removing its direct `SpatialDataCache.referenceEntityByKey(...)` lookup.
- 2026-03-27: Repointed sync reference POI/entity-key resolution helpers in `RealmReferenceEntity` and `GDASpatialDataResultEntity` at GRDB-backed user-data/cache services, removing another cluster of direct `SpatialDataCache` lookups from marker dedupe and POI materialization paths.
- 2026-03-27: Removed the last direct `SpatialDataCache.referenceEntityByGenericLocation(...)` fallback from the sync marker-deduplication path in `RealmReferenceEntity`, leaving that helper on direct GRDB user-data reads only.
- 2026-03-27: Replaced the remaining direct `SpatialDataCache` tracked-tile calculations in `RealmSpatialReadContract` and `GRDBSpatialCacheMaintenanceService` with direct GRDB user-data-store reference tile computation, leaving only the legacy fallback service as error handling.
- 2026-03-27: Removed the legacy `TileData` backfill path from road/intersection/tile-snapshot graph reads in `GRDBSpatialCacheMaintenanceService` and `SpatialDataCache`, leaving those graph resolvers dependent on mirrored GRDB cache payloads instead of opportunistically seeding from Realm cache tiles.
- 2026-03-27: Removed the legacy `TileData` backfill path from tile metadata/body reads as well, so tile fetch status, cached ETag, and raw tile-body compatibility helpers now reflect only mirrored GRDB cache state.
- 2026-03-27: Removed the last on-demand legacy `TileData` seed path from POI lookup, POI predicate reads, and POI-selection metadata writes in `GRDBSpatialCacheMaintenanceService` and `SpatialDataCache`, so those compatibility helpers now observe mirrored GRDB cache state only instead of bulk-importing Realm cache tiles on first miss.
- 2026-03-27: Pruned the remaining dead `fallbackTileDataLookup` compatibility parameters from the mirror-backed tile/road/intersection helpers and their backend tests, so the cache surface no longer advertises a Realm-tile fallback path that no production code can use.
- 2026-03-27: Removed the remaining Realm merge fallback from `SpatialDataCacheRuntime` nearby-marker and generic-location compatibility reads, so those runtime helpers now reflect the direct GRDB user-data store only instead of reviving Realm-only references when both stores disagree.
- 2026-03-27: Removed the remaining Realm-only generic-location search fallback from `GenericLocationSearchProvider`, so `SpatialDataCache.searchByKey(...)` and provider-backed generic-location recents no longer project Realm reference rows when the direct GRDB user-data store misses.
- 2026-03-27: Removed the last live `SpatialDataCache` reference-query fallback by switching runtime `referenceEntity(byID:)` and tracked-tile reference enumeration to the direct GRDB user-data store, and deleted the now-unreferenced Realm reference-query helper block from `SpatialDataCache`.
- 2026-03-27: Removed the implicit production Realm cache-maintenance fallback by making `GRDBSpatialCacheMaintenanceService` default to GRDB-only behavior and repointing `SpatialDataCacheRuntime` default tile write/refresh/expire operations at that GRDB cache service instead of direct Realm cache mutations.
- 2026-03-27: Deleted the now-unreferenced `RealmSpatialCacheMaintenanceService` adapter plus the `SpatialDataCache` Realm cache-maintenance helpers that only existed to feed it, leaving cache maintenance on the GRDB service path and shrinking another Realm-only compatibility island.
- 2026-03-27: Removed another dead `SpatialDataCache` Realm-only helper cluster by deleting unused Realm-backed route/intersection query helpers and the file’s direct `RealmSwift` import while keeping the remaining mirror-backed tile metadata helpers needed by backend tests.
- 2026-03-27: Removed the direct-service dependency on `SpatialReadContract` from `GRDBRouteStorageService` and `GRDBReferenceStorageService`, then replaced the default `RealmSpatialReadContract` surface with a direct-service-backed `GRDBSpatialReadContract` so contract-backed reads now sit on the same GRDB route/reference/POI/graph services as production defaults.
- 2026-03-27: Renamed the old `RealmSpatialReadContract.swift` container to `GRDBSpatialReadContract.swift` so the backend file inventory, Xcode project, and current plan language match the now-direct GRDB-backed read adapter.
- 2026-03-27: Rebatched the remaining work into three medium slices: shipped contract-bridge removal, runtime cache-shell deletion, and importer-only Realm containment.
- 2026-03-27: Started slice 1 by removing `DataContractRegistry` installation from production app bootstrap and switching preview sample bootstrap to direct `StorageServiceRegistry` service defaults; the remaining contract bridge is now compatibility/test scaffolding rather than part of the default app startup path.
- 2026-03-27: Removed the app-owned `StorageServiceRegistry.installContractBackedDefaults(...)` shim and moved the remaining contract-backed service setup into the affected unit tests, shrinking another test-only compatibility helper out of production code.
- 2026-03-27: Completed slice 1 by moving `DataContractRegistry`, `CompositeSpatialDataContract`, `GRDBSpatialReadContract`, and the Realm-backed write adapters into `apps/ios/UnitTests/Support`, deleting their app/package target ownership, splitting `PointOfInterestMaterializer` into backend production code, and refreshing the boundary checks plus backend inventory to the current `24`-file package-owned Realm set.
- 2026-03-27: Completed slice 2 by deleting `SpatialDataCacheRuntime`, `SpatialDataCache`, the search-provider/geocoder registration layer, and `RealmSpatialGraphResolver`, rewiring `StorageServiceRegistry` sync graph fallbacks straight to loaded snapshots plus `GRDBSpatialCacheMaintenanceService`, and refreshing tests/docs/checkers to the current `23`-file package-owned Realm set.
- 2026-03-27: Completed slice 3 by removing the GRDB cache service’s remaining `TileData`/Realm-object transport, converting the cache-side tile/address/road/intersection support models to plain value-compatible runtime types, and deleting cache-specific Realm config plus cache-migration setup so the only remaining live Realm responsibility is the one-time user-data importer/database path.

## Next Steps
1. Monitor the rollout window for the direct GRDB store and, when it is safe, delete the one-time Realm importer plus the remaining test-only compatibility scaffolding that exercises it.

## Assumptions
- The migration base is the current `modular` branch, not `main`.
- GRDB may live in shared storage modules if that supports the intended future cross-platform direction.
- One GRDB database is the default unless runtime evidence later justifies splitting cache and durable data.
- Shared public feature-facing surfaces should remain domain/value/service oriented even when GRDB is used in shared code.
- App-owned stores/loaders remain the default UI observation boundary.
- Transitional adapters are allowed only when they accelerate removal of the current Realm-backed ingress rather than becoming another long-lived compatibility layer.
- Tile cache, cached addresses, and POI recents/selection state are disposable on upgrade; only user-owned durable route/reference data is imported in the first cutover batch.
- The rollout endgame is importer-only Realm containment followed by full Realm deletion once the upgrade window is considered complete enough.

## References
- Historical boundary/readiness detail: `docs/plans/artifacts/2026-03-11-realm-readiness-audit.md`
- Historical Realm backend candidate detail: `docs/plans/artifacts/2026-03-11-realm-backend-candidate.md`
- `SSLanguage` maintenance-only plan: `docs/plans/language_modularization_plan.md`
