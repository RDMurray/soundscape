<!-- Copyright (c) Soundscape Community Contributers. -->

# Realm Backend Candidate

Date: 2026-03-11

## Summary
This document defines the first concrete backend target/package candidate now that the Realm infrastructure audit has no mixed files.

The candidate is intentionally narrow:
- include the `17` backend-ready Realm infrastructure files
- exclude the `3` runtime-owned iOS composition/preview files
- keep the remaining app-side dependency surface to the minimal runtime-hook declarations that the backend still references

This is a boundary-definition artifact, not the package split itself.

## Candidate Files
`apps/ios/GuideDogs/Code/Data/Infrastructure/Realm/**`

Backend-ready files:
- `Address.swift`
- `GDASpatialDataResultEntity.swift`
- `Intersection.swift`
- `IntersectionRoadId.swift`
- `OsmTag.swift`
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
- `SpatialDataCache.swift`
- `TileData.swift`

Runtime-owned exclusions:
- `DataContractRegistry+RealmDefaults.swift`
- `Samplable.swift`
- `SpatialDataContext.swift`

## Minimal App-Side Support Surface
The current prototype boundary depends on three declaration-only app-side hooks that now live in [RealmBackendHooks.swift](/Users/robbie/src/soundscape/apps/ios/GuideDogs/Code/Data/Spatial%20Data/RealmBackendHooks.swift):

- `SpatialDataMigration`
- `RouteRuntime`
- `ReferenceEntityRuntime`

These are the remaining non-backend declarations that the backend-ready Realm files reference directly.

Current compile-time usage:
- `RealmMigrationTools.swift` extends `SpatialDataMigration`
- `Route+Realm.swift` uses `RouteRuntime`
- `RealmReferenceEntity.swift` uses `ReferenceEntityRuntime`

The prototype currently also depends on two small non-runtime support files:

- [SecondaryRoadsContext.swift](/Users/robbie/src/soundscape/apps/ios/GuideDogs/Code/Data/Spatial%20Data/SecondaryRoadsContext.swift)
- [SpatialDataDefaults.swift](/Users/robbie/src/soundscape/apps/ios/GuideDogs/Code/Data/Spatial%20Data/SpatialDataDefaults.swift)

## Prototype Boundary Rule
The first backend target/package candidate should therefore be modeled as:

1. The `17` backend-ready Realm files above.
2. A small app-side support surface providing `SpatialDataMigration`, `RouteRuntime`, `ReferenceEntityRuntime`, `SecondaryRoadsContext`, and `SpatialDataDefaults`.
3. No inclusion of `SpatialDataContext.swift`, `Samplable.swift`, or `DataContractRegistry+RealmDefaults.swift`, and no backend-ready file references to `SpatialDataContextRuntime`, `DataRuntimeProviderRegistry`, `UIRuntimeProviderRegistry`, or `AppContext`.

## Validation
Use:

```bash
bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh
```

This checker verifies:
- every Swift file under `Data/Infrastructure/Realm` is classified as either backend-ready or runtime-owned
- the file counts still match the audited boundary (`17` backend-ready, `3` runtime-owned)
- the required app-side support declarations still exist in `RealmBackendHooks.swift`, `SecondaryRoadsContext.swift`, and `SpatialDataDefaults.swift`
- only `RealmMigrationTools.swift`, `Route+Realm.swift`, and `RealmReferenceEntity.swift` consume the app-side hook declarations
- backend-ready files do not reach unrelated runtime globals such as `SpatialDataContextRuntime`, `DataRuntimeProviderRegistry`, `UIRuntimeProviderRegistry`, or `AppContext`

## Next Step
The next implementation step after this executable boundary prototype is to decide whether `SecondaryRoadsContext.swift` and `SpatialDataDefaults.swift` should move into the backend/common layer before attempting a physical target/package extraction.
