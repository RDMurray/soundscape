<!-- Copyright (c) Soundscape Community Contributers. -->

# Realm Replaceability Readiness Audit

Date: 2026-03-11

## Conclusion
Realm is not fully replaceable yet.

The app-facing caller surface is largely contract-first, and the Realm backend inventory no longer has mixed files. Backend extraction is still a follow-on step because the runtime/composition files that should stay in `apps/ios` have not been split into a separate target/package boundary yet. The current inventory of `apps/ios/GuideDogs/Code/Data/Infrastructure/Realm/**` is:

- `20` backend-ready files
- `0` mixed files
- `3` runtime-owned files that should stay in `apps/ios` when a backend target/package is introduced

## Coupling Clusters
- `DataRuntimeProviderRegistry`: `SpatialDataContext.swift`
- `NotificationCenter`: `SpatialDataContext.swift`
- `GDATelemetry`: `SpatialDataContext.swift`
- App lifecycle/resource globals: `SpatialDataContext.swift` uses `Bundle.main`, `UserDefaults`, and `UIApplication`
- Preview/UI glue: `Samplable.swift` imports `SwiftUI` and bootstraps preview data

## File Classification
### Backend-ready
These can remain in the backend target once the mixed/runtime-owned files stop pulling app-runtime concerns back across the boundary.

- `TileData.swift`: Realm cache model only
- `RouteRealmError.swift`: backend error surface only
- `RealmString.swift`: Realm string wrapper only
- `RealmHelper.swift`: Realm configuration/database access only
- `Address.swift`: Realm-backed POI/cache model
- `OsmTag.swift`: Realm-backed value/model helper
- `RealmBackend.swift`: backend-owned installer surface for default contract installation plus runtime-hook wiring
- `RealmBackendHooks.swift`: backend-owned runtime-hook declarations consumed by `RealmBackend.swift`, `Route+Realm.swift`, and `RealmReferenceEntity.swift`
- `IntersectionRoadId.swift`: Realm-backed relation model
- `RealmRouteWaypoint.swift`: Realm-backed route waypoint model/mapping
- `RealmSpatialReadContract.swift`: async contract reads over backend-local cache/models
- `RealmSpatialWriteContract.swift`: async contract writes now route cache-reset marker-removal side effects through `RealmReferenceEntity`
- `RealmMigrationTools.swift`: migration helper now routes failure reporting through `RealmMigrationRuntime`
- `GDASpatialDataResultEntity.swift`: backend entity model only; debug quick-look runtime moved into an iOS extension
- `Intersection.swift`: backend intersection model; duplicate-intersection telemetry now routes through `IntersectionRuntime`
- `Route+Realm.swift`: route persistence now delegates cloud-sync, notification, and active-route mutation side effects through semantic `RouteRuntime` operations
- `SpatialDataDefaults.swift`: shared backend/runtime spatial-data constants only
- `SpatialDataCache.swift`: backend search/cache logic only; telemetry routes through `SpatialDataCacheRuntime` and the bootstrap/reverse-geocoder composition entry points now live outside the backend file
- `RealmRoute.swift`: backend route model/mapping only; `RouteRuntime` and route-active UI/runtime helpers now live outside the backend file
- `RealmReferenceEntity.swift`: backend marker model/mapping only; marker cloud sync, destination mutation, callout-history cleanup, and cache-reset/remove dispatch now route through semantic `ReferenceEntityRuntime` helpers that live outside the backend file

### Runtime-owned
These should remain in `apps/ios` runtime/composition code and be excluded from the first backend target candidate.

- `SpatialDataContext.swift`: app lifecycle, notifications, initial cloud sync, audio-engine updates, bundle resources, defaults, and UI presentation
- `DataContractRegistry+RealmDefaults.swift`: concrete backend installation into the iOS composition root
- `Samplable.swift`: preview/test sample data and `SwiftUI` preview environment glue

## First Refactor Slice
Completed on 2026-03-11:

1. Split `RealmRoute.swift` and `RealmReferenceEntity.swift` so their `DataRuntimeProviderRegistry` usage moves behind iOS-owned runtime adapters or explicit backend callback dependencies.
2. Keep the persistence/model logic in those files backend-local while routing the first notification/telemetry slice in `Route+Realm.swift`, `RealmSpatialWriteContract.swift`, and `RealmMigrationTools.swift` through explicit runtime integrations.
3. Do not attempt a backend target/package split in the same change.

## Follow-on Refactor Order
After the route/reference runtime chokepoints and the remaining marker-side sequencing are removed:

1. Keep `SpatialDataContext.swift`, `DataContractRegistry+RealmDefaults.swift`, and `Samplable.swift` runtime-owned and out of the first backend target/package candidate.
2. Use `docs/plans/artifacts/2026-03-11-realm-backend-candidate.md` and `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh` as the current source of truth for the first backend candidate boundary.
3. Use the current executable boundary prototype: `20` backend-ready Realm files with backend-owned runtime hooks in `RealmBackendHooks.swift`, enforced by `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`.
4. Re-run the audit and low-noise validation flow after any boundary simplification, then decide whether to physically extract the backend candidate as a separate target/package.
