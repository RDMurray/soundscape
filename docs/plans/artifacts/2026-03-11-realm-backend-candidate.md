<!-- Copyright (c) Soundscape Community Contributers. -->

# Realm Backend Candidate

Date: 2026-03-12

## Summary
This document defines the first concrete backend target/package candidate now that the Realm infrastructure audit has no mixed files.

The candidate is intentionally narrow:
- include the `20` backend-ready Realm infrastructure files
- exclude the `3` runtime-owned iOS composition/preview files
- keep the remaining non-backend production caller surface to the startup-only `RealmBackend` entrypoints

This is a boundary-definition artifact, not the package split itself.

## Adjacent Support Bundle
The remaining iOS-only geometry/search support files that the candidate still needs are now co-located under `apps/ios/GuideDogs/Code/Data/Infrastructure/Realm/Support/`:

- `AddressFormatter.swift`
- `AddressGeocoderProtocol.swift`
- `AddressSearchProvider.swift`
- `CoreLocation+Extensions.swift`
- `DirectionRange.swift`
- `Geocoder.swift`
- `GeocodedAddress.swift`
- `GenericLocationSearchProvider.swift`
- `GeoJsonFeature.swift`
- `GeoJsonGeometry.swift`
- `OSMPOISearchProvider.swift`
- `POISearchProviderProtocol.swift`
- `Road.swift`
- `RoadDirection.swift`

The backend-ready Realm files plus this adjacent support bundle now avoid direct reach-backs to app-global localization/logging/network helpers; those calls dispatch through `RealmBackendSupportRuntime`, configured from `RealmBackend.install(with:)`.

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
`SoundscapeIOSData` is now wired into the app and unit-test targets as the real `apps/ios` package bridge surface, and the backend candidate no longer reaches directly into `DataContractRegistry`, app-side geocoder telemetry, or route/detail persistence helpers. The next implementation step is the remaining support-slice/package-compatibility cleanup that the first SwiftPM extraction attempt exposed. After that, the backend candidate can be extracted as a separate product/package using the `20` backend-ready Realm files plus the adjacent `Realm/Support` bundle.
