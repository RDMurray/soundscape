<!-- Copyright (c) Soundscape Community Contributers. -->

# GRDB Migration Plan

Last updated: 2026-03-24

## Summary
Migrate from the current Realm-backed `modular` architecture to a GRDB-backed shared storage architecture without making app, feature, or serialization code database-API-shaped.

The target end state is:
- GRDB-backed storage modules may live in shared code where that supports the intended cross-platform direction.
- Shared public surfaces stay domain/value/service oriented rather than exposing Realm objects, GRDB records, or backend observation/query types.
- App-owned stores/loaders remain the default UI observation boundary.
- The current app-facing Realm model aliases and `DataContractRegistry.spatialData` ingress are retired from production feature code.

This document is the single durable source of truth for the migration target, execution order, validation expectations, and current status. The separate data modularization north-star document is retired.

## Scope
In scope:
- Replacing the current Realm-backed storage path with a GRDB-backed shared storage implementation
- Shared storage/repository/service design for routes, references, POIs, tiles/cache, and maintenance flows
- Retiring app-facing Realm model usage and the `DataContractRegistry.spatialData` ingress
- Preserving domain/value-first app surfaces for feature logic, sharing, import/export, and serialization
- Consolidating the migration plan and agent guidance so future work survives context resets cleanly

Out of scope:
- Android implementation work
- UI redesign unrelated to storage migration
- New abstraction families that duplicate database APIs without improving caller boundaries
- Keeping Realm live-object semantics as a design goal

## Current Status
Current assessment as of 2026-03-24:
- `modular` is the correct migration base. It already removed a large amount of direct Realm coupling compared with `main`.
- `SSDataStructures`, `SSGeo`, `SSLanguage`, `SSDataDomain`, and `SSDataContracts` are already extracted into `apps/common`.
- The current production storage ingress is still `DataContractRegistry.spatialData`, backed by the Realm implementation under `apps/ios`.
- `apps/ios/Package.swift` still exposes `SoundscapeIOSData` and `SoundscapeIOSRealm`; those remain part of the current codebase until the GRDB migration replaces them.
- UI state is already app-owned rather than Realm-observed. Current marker/route/detail flows use app-owned `ObservableObject` stores/loaders and explicit refresh/notification paths, not live Realm UI observation.
- Remaining app-facing backend aliases and Realm-derived model usage are migration debt. They were acceptable transitional seams for the Realm boundary cleanup, but they are not the GRDB target arrangement.

## Current Transition Inventory
The remaining production Realm-shaped surfaces are concentrated in a small set of patterns that should drive migration order.

### App-facing backend alias/runtime hub
- `apps/ios/GuideDogs/Code/Data/Models/Temp Models/ReferenceEntity.swift`

This file still centralizes:
- `typealias GDASpatialDataResultEntity`
- `typealias Intersection`
- `typealias TileData`
- `SpatialDataAppRuntime` wrappers over `SpatialDataCacheRuntime`

This hub is useful as a current inventory seam, but it is not a target abstraction. The migration should remove it, not build on it.

### Backend-type consumers
Current production code that still directly speaks backend-shaped types includes:
- `Intersection`-heavy behavior/geocoder/preview flows:
  - `Behaviors/Default/Callouts/IntersectionCallout.swift`
  - `Behaviors/Default/IntersectionGenerator.swift`
  - `Generators/Geocoding/ReverseGeocoderContext.swift`
  - `Generators/Geocoding/ReverseGeocoderResultTypes.swift`
  - `Data/Spatial Data/SecondaryRoadsContext.swift`
  - `Data/Spatial Data/Protocols/SpatialDataViewProtocol.swift`
  - `Data/Preview/IntersectionDecisionPoint.swift`
  - `Data/Preview/IntersectionSearchResult.swift`
  - `Data/Preview/IntersectionFinder.swift`
  - `Data/Preview/RoadAdjacentDataView.swift`
  - `Data/Models/Helpers/Roundabout.swift`
- `TileData`-shaped read assembly:
  - `Data/Spatial Data/SpatialDataView.swift`
  - `Data/Infrastructure/Realm/SpatialDataContext.swift`
- `GDASpatialDataResultEntity`-specific convenience or casting:
  - `Data/Models/Extensions/OSM Entity/GDASpatialDataResult+Extensions.swift`
  - `Data/Models/Extensions/OSM Entity/GDASpatialDataResultEntity+Distance.swift`
  - small casts in `ReferenceEntity.swift`

### Central runtime-shim consumers
Current production files still depending on `SpatialDataAppRuntime` include:
- `Data/Services/OSM/OSMServiceModel.swift`
- `Data/Spatial Data/SecondaryRoadsContext.swift`
- `Generators/Geocoding/ReverseGeocoderResultTypes.swift`
- `Data/Destination Manager/DestinationManager.swift`
- `Data/Preview/RoadAdjacentDataView.swift`
- `Data/Infrastructure/Realm/SpatialDataContext.swift`

### `DataContractRegistry.spatialData` call-site clusters
The current production ingress is broad but clustered enough to migrate by slice:
- routes and references UI/editing/loading:
  - `Visual UI/Observable Data Stores/MarkerLoader.swift`
  - `Visual UI/Observable Data Stores/RouteLoader.swift`
  - `Visual UI/Helpers/Routes/Route Detail/RouteDetail.swift`
  - `Visual UI/Views/Markers & Routes/**`
  - `Visual UI/Helpers/Location/**`
  - `Data/Destination Manager/DestinationManager.swift`
- cloud/backup/import/export:
  - `Data/Services/Cloud/CloudKeyValueStore+Markers.swift`
  - `Data/Services/Cloud/CloudKeyValueStore+Routes.swift`
  - `Data/Serialization/**`
  - `Visual UI/View Controllers/Settings/StatusTableViewController.swift`
- runtime/behavior/detail loading:
  - `Behaviors/Default/**`
  - `Behaviors/Preview/PreviewBehavior.swift`
  - `Behaviors/Onboarding/OnboardingCalloutGenerator.swift`
  - `Visual UI/Observable Data Stores/BeaconDetailStore.swift`
  - `App/Helpers/BeaconDemoHelper.swift`

### First slice recommendation
Start implementation with routes and references:
- those flows already have the cleanest shared domain/value surfaces (`Route`, `RouteWaypoint`, `ReferenceEntity`)
- their call sites are numerous but conceptually straightforward
- they unlock marker/route UI, destination flows, sharing, and backup paths
- they do not require solving the `Intersection`/tile read-model problem first

## Architecture Target
### Core direction
- Keep `apps/common` as the shared cross-platform area for portable domain models, helper logic, storage-facing values, and shared storage implementations that genuinely belong there.
- Keep feature/business logic, serialization logic, and higher-level runtime behavior expressed in domain values and intent-oriented service APIs.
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

## Implementation Phases
### 1. Plan and instruction consolidation
- Rewrite this plan so it contains the full migration target, execution order, validation expectations, and assumptions.
- Update `AGENTS.md` so future sessions use this document as the single authoritative migration guide.
- Retire `docs/plans/data_modularization_north_star.md`.

### 2. Shared storage API definition
- Define shared storage/repository/service surfaces shaped around app intents for routes, references, POIs, tiles/cache, and maintenance flows.
- Reuse existing domain/value types where possible rather than introducing DTO families.
- Identify any missing shared read-model/projection values needed to replace app-facing Realm types cleanly.

### 3. Remove app-facing backend model dependence
- Replace production app-feature dependence on `GDASpatialDataResultEntity`, `Intersection`, `TileData`, and similar backend types.
- Replace those uses with shared domain values, shared projections, or app-owned presentation wrappers.
- Remove or narrow backend alias hubs and runtime shims that only centralize backend leakage rather than eliminating it.

### 4. Build the GRDB-backed shared implementation
- Add GRDB-backed shared storage implementations for the agreed service/repository surfaces.
- Port behavior by functional slice rather than mirroring Realm file structure.
- Preserve external behavior for route persistence, marker/reference semantics, POI/address formatting, backup/restore, and tile/cache lifecycle.

### 5. Migrate the iOS read side
- Repoint app-owned loaders/stores to the new shared GRDB-backed services.
- Where observation is useful, keep it inside app-owned stores and publish app-level values or view models.
- Replace explicit notification/refetch loops only where GRDB-backed observation clearly simplifies the code without leaking backend concerns upward.

### 6. Migrate the iOS write side
- Replace `DataContractRegistry.spatialData` production call sites across editing, routing, destination management, backup/restore, sharing, and import/export flows.
- Introduce explicit app/service-level write commands where necessary so caller intent remains readable after the registry ingress is removed.

### 7. Remove Realm infrastructure
- Delete Realm-backed app/runtime dependencies once behavior parity exists.
- Remove transitional adapters and fallback shims that were only needed for the Realm package split.
- Keep only true migration utilities that are still needed to move persisted data into the new store.

## Validation Strategy
During migration:
- Keep using current modularization checks while Realm remains in the tree:
  - `bash apps/common/Scripts/check_forbidden_imports.sh`
  - `swift test --package-path apps/common -q`
  - `swift test --package-path apps/ios -q`
  - `swift build --package-path apps/ios --target SoundscapeIOSRealm`
  - `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`
  - `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`
- Add GRDB-backed test coverage as new shared storage slices land.
- Replace Realm-specific architectural checks with GRDB/shared-storage checks once the migration reaches the point where those old checks stop representing the real boundary.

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
- 2026-03-24: Reframed the migration target around a GRDB-backed shared storage architecture instead of continuing to treat `DataContractRegistry.spatialData` plus the Realm package split as the permanent destination. This plan is now the single durable execution document, and the separate north-star doc is retired.
- 2026-03-24: Updated `AGENTS.md` and the plan standards so future sessions read the GRDB migration from one source instead of reconciling conflicting Realm-era guidance.
- 2026-03-24: Added the concrete transition inventory for the remaining backend aliases, runtime shims, and `DataContractRegistry.spatialData` call-site clusters so the next implementation batch can start from a known hotspot map rather than rediscovering it.
- 2026-03-24: Confirmed that current UI state is already app-owned rather than Realm-observed. Marker, route, and detail flows use app-owned `ObservableObject` stores/loaders and explicit refresh paths, which reduces the migration risk of moving away from Realm live-object semantics.
- 2026-03-20 to 2026-03-24: Completed the Realm modularization cleanup that extracted the shared portable core into `apps/common`, narrowed direct app imports of `SoundscapeIOSRealm`, and concentrated the remaining Realm coupling into a smaller transitional surface that can now be replaced rather than further polished.

## Next Steps
1. Complete classification of the remaining app-facing backend model usages (`GDASpatialDataResultEntity`, `Intersection`, `TileData`, `SpatialDataCacheRuntime`, and related aliases) into:
   - replace with shared domain values
   - replace with shared projections/read models
   - keep temporarily behind migration-only adapters
2. Convert the inventory above into an explicit replacement matrix:
   - routes/reference CRUD and metadata -> shared domain services
   - intersection/tile spatial reads -> shared projections/read models
   - residual cache/bootstrap hooks -> temporary adapters with removal owners
3. Define and implement the first shared GRDB-backed service slice for routes and references.
4. Add or adapt parity tests for that slice before swapping the first production call sites.

## Assumptions
- The migration base is the current `modular` branch, not `main`.
- GRDB may live in shared storage modules if that supports the intended future cross-platform direction.
- Shared public feature-facing surfaces should remain domain/value/service oriented even when GRDB is used in shared code.
- App-owned stores/loaders remain the default UI observation boundary.
- This is a substantial rewrite; transitional adapters are allowed, but only when they accelerate removal of the current Realm-backed ingress rather than becoming another long-lived compatibility layer.

## References
- Historical boundary/readiness detail: `docs/plans/artifacts/2026-03-11-realm-readiness-audit.md`
- Historical Realm backend candidate detail: `docs/plans/artifacts/2026-03-11-realm-backend-candidate.md`
- `SSLanguage` maintenance-only plan: `docs/plans/language_modularization_plan.md`
