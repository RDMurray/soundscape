<!-- Copyright (c) Soundscape Community Contributers. -->

# Realm Backend Candidate

Date: 2026-03-11

## Summary
This document defines the first concrete backend target/package candidate now that the Realm infrastructure audit has no mixed files.

The candidate is intentionally narrow:
- include the `20` backend-ready Realm infrastructure files
- exclude the `3` runtime-owned iOS composition/preview files
- keep the remaining non-backend production caller surface to the startup-only `RealmBackend` entrypoints

This is a boundary-definition artifact, not the package split itself.

## Candidate Files
`apps/ios/GuideDogs/Code/Data/Infrastructure/Realm/**`

Backend-ready files:
- `Address.swift`
- `GDASpatialDataResultEntity.swift`
- `Intersection.swift`
- `IntersectionRoadId.swift`
- `OsmTag.swift`
- `RealmBackend.swift`
- `RealmBackendHooks.swift`
- `RealmHelper.swift`
- `RealmMigrationTools.swift`
- `RealmReferenceEntity.swift`
- `RealmRoute.swift`
- `RealmRouteWaypoint.swift`
- `RealmSpatialReadContract.swift`
- `RealmSpatialWriteContract.swift`
- `RealmString.swift`
- `Route+Realm.swift`
- `RouteRealmError.swift`
- `SpatialDataDefaults.swift`
- `SpatialDataCache.swift`
- `TileData.swift`

Runtime-owned exclusions:
- `DataContractRegistry+RealmDefaults.swift`
- `Samplable.swift`
- `SpatialDataContext.swift`

## Backend-Owned Runtime Hook Surface
The runtime hook declarations that the backend-ready files reference now live in backend-owned [RealmBackendHooks.swift](/Users/robbie/src/soundscape/apps/ios/GuideDogs/Code/Data/Infrastructure/Realm/RealmBackendHooks.swift):

- `RouteRuntime`
- `ReferenceEntityRuntime`

Current compile-time usage:
- `RealmBackend.swift` configures `RouteRuntime` and `ReferenceEntityRuntime`
- `Route+Realm.swift` uses `RouteRuntime`
- `RealmReferenceEntity.swift` uses `ReferenceEntityRuntime`

`SecondaryRoadsContext` now lives in [SecondaryRoadsContext.swift](/Users/robbie/src/soundscape/apps/common/Sources/SSDataDomain/SecondaryRoadsContext.swift), so the backend candidate no longer depends on any app-side support file.

## Prototype Boundary Rule
The first backend target/package candidate should therefore be modeled as:

1. The `20` backend-ready Realm files above.
2. The backend-owned runtime hooks in `RealmBackendHooks.swift`.
3. No inclusion of `SpatialDataContext.swift`, `Samplable.swift`, or `DataContractRegistry+RealmDefaults.swift`, and no backend-ready file references to `SpatialDataContextRuntime`, `DataRuntimeProviderRegistry`, `UIRuntimeProviderRegistry`, or `AppContext`.

## Validation
Use:

```bash
bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh
```

This checker verifies:
- every Swift file under `Data/Infrastructure/Realm` is classified as either backend-ready or runtime-owned
- the file counts still match the audited boundary (`20` backend-ready, `3` runtime-owned)
- the required backend-owned runtime-hook declarations still exist in `RealmBackendHooks.swift`
- only `RealmBackend.swift`, `Route+Realm.swift`, and `RealmReferenceEntity.swift` consume the runtime-hook declarations
- backend-ready files do not reach unrelated runtime globals such as `SpatialDataContextRuntime`, `DataRuntimeProviderRegistry`, `UIRuntimeProviderRegistry`, or `AppContext`

## Next Step
The next implementation step after this simplified executable boundary prototype is to physically extract the backend candidate as a separate target/package, then pull the remaining iOS-only geometry/search support files across that boundary.
