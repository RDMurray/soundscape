<!-- Copyright (c) Soundscape Community Contributers. -->

# Realm Backend Candidate

Date: 2026-03-13

## Summary
This document defines the first concrete backend target/package candidate now that the Realm infrastructure audit has no mixed files.

The candidate is intentionally narrow:
- include the `23` backend-ready Realm infrastructure files
- exclude the `3` runtime-owned iOS composition/preview files
- keep the remaining non-backend production caller surface to the startup-only `RealmBackend` entrypoints

This began as a boundary-definition artifact and now also records the first successful app/test-target consumption of the physical package product.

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
- `RoadDirection.swift`

The backend-ready Realm files plus this adjacent support bundle now avoid direct reach-backs to app-global localization/logging/network helpers; those calls dispatch through `RealmBackendSupportRuntime`, configured from `RealmBackend.install(with:)`.
The app-facing `Road` protocol now lives in `apps/ios/Sources/SoundscapeIOSData/Road.swift` with the other iOS bridge shims instead of the Realm support bundle.

## Package-Support Files
The first physical `SoundscapeIOSRealm` package target now also uses a small package-support layer that lives beside the Realm root so SwiftPM can compile the audited backend slice without pulling the full app target into the package:

- `Array+Extensions.swift`
- `MKCoordinateRegion+Extensions.swift`
- `RealmPOISupport.swift`
- `SortStyle.swift`
- `SpatialDataEntityDebugRuntime.swift`

These files are package-support helpers, not part of the audited `24` backend-ready file count and not part of the `3` runtime-owned exclusions. The specialized iOS storage contract family plus the contract-backed route/marker parameter helper surface now live in `apps/ios/Sources/SoundscapeIOSData`, so the Realm helper layer no longer owns that package-facing protocol surface; it now keeps only backend-local POI helpers plus the small internal `SortStyle.swift` shim that the standalone package build still expects from the monolithic app target. Roundabout synthesis now lives app-owned in `apps/ios/GuideDogs/Code/Data/Models/Helpers/Roundabout.swift` instead of the package-support slice.

## Candidate Files
`apps/ios/GuideDogs/Code/Data/Infrastructure/Realm/**`

Backend-ready files:
- `Address.swift`
- `GDASpatialDataResultEntity.swift`
- `GRDBEstimatedAddressService.swift`
- `GRDBSpatialCacheReadService.swift`
- `GRDBPointOfInterestStorageService.swift`
- `GRDBReferenceStorageService.swift`
- `GRDBRouteStorageService.swift`
- `GRDBSpatialCacheMaintenanceService.swift`
- `GRDBSpatialGraphReadService.swift`
- `GRDBUserDataStore+Realm.swift`
- `Intersection.swift`
- `IntersectionRoadId.swift`
- `OsmTag.swift`
- `PointOfInterestMaterializer.swift`
- `RealmBackend.swift`
- `RealmBackendHooks.swift`
- `RealmHelper.swift`
- `RealmMigrationTools.swift`
- `RealmReferenceEntity.swift`
- `RealmRoute.swift`
- `RealmRouteWaypoint.swift`
- `RealmString.swift`
- `Route+Realm.swift`
- `SpatialDataDefaults.swift`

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
- `GRDBRouteStorageService.swift` uses `RouteRuntime`
- `Route+Realm.swift` uses `RouteRuntime`
- `GRDBReferenceStorageService.swift` uses `ReferenceEntityRuntime`

`SecondaryRoadsContext` now lives in [SecondaryRoadsContext.swift](/Users/robbie/src/soundscape/apps/common/Sources/SSDataDomain/SecondaryRoadsContext.swift), so the backend candidate no longer depends on any app-side support file.

## Prototype Boundary Rule
The first backend target/package candidate should therefore be modeled as:

1. The `23` backend-ready Realm files above.
2. The backend-owned runtime hooks in `RealmBackendHooks.swift`.
3. No inclusion of `SpatialDataContext.swift`, `Samplable.swift`, or `DataContractRegistry+RealmDefaults.swift`, and no backend-ready file references to `SpatialDataContextRuntime`, `DataRuntimeProviderRegistry`, `UIRuntimeProviderRegistry`, or `AppContext`.

## Validation
Use:

```bash
bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh
```

This checker verifies:
- every Swift file under `Data/Infrastructure/Realm` is classified as either backend-ready or runtime-owned
- package-support helper files are explicitly classified and accounted for separately
- the file counts still match the audited boundary (`23` backend-ready, `3` runtime-owned, `5` package-support)
- the required backend-owned runtime-hook declarations still exist in `RealmBackendHooks.swift`
- only `RealmBackend.swift`, `GRDBRouteStorageService.swift`, `Route+Realm.swift`, and `GRDBReferenceStorageService.swift` consume the runtime-hook declarations
- backend-ready files do not reach unrelated runtime globals such as `SpatialDataContextRuntime`, `DataRuntimeProviderRegistry`, `UIRuntimeProviderRegistry`, or `AppContext`
- the `Soundscape` Xcode target keeps explicit `SoundscapeIOSData` / `SoundscapeIOSRealm` package-product dependencies and framework links
- app-owned `#if !canImport(SoundscapeIOSRealm)` compatibility wrappers stay confined to the current audited fallback file list
- package-owned Realm files do not drift back into the `Soundscape` app target's direct sources build phase

## Current Cutover State
`SoundscapeIOSData` is wired into the app and unit-test targets as the real `apps/ios` package bridge surface, and `SoundscapeIOSRealm` is now consumed explicitly by the `Soundscape` app target while the runtime-owned files (`SpatialDataContext.swift`, `Samplable.swift`, and `DataContractRegistry+RealmDefaults.swift`) remain app-owned. The package still builds in Swift 5 mode with concurrency diagnostics left as warnings during the extraction phase.

The first post-cutover surface cleanup is also in place:
- `ReferenceEntityRuntime` is back to package-internal/testable-only reachability instead of being exported as part of the package API.
- `RealmBackend.AddedReferenceEntityType` is the public app-facing bridge for marker-add telemetry callback typing.
- `RealmBackend.RuntimeIntegration` and `RealmBackendSupportRuntime.Integration` now expose public initializers without exporting their stored callback closures as mutable public API.
- The former `RealmPackage*` layer now uses stable file names throughout (`RealmPOISupport.swift`, `SortStyle.swift`, `Array+Extensions.swift`, `MKCoordinateRegion+Extensions.swift`, and `SpatialDataEntityDebugRuntime.swift`), so follow-on cleanup can focus on surface area instead of temporary bridge naming.
- The specialized iOS storage contract family and the contract-backed route/marker parameter helper surface now live in `SoundscapeIOSData` instead of the Realm helper slice, and the former `RealmContractSupport.swift` package-support file is gone.
- The first declaration-level helper trim is also in place: `GDASpatialDataResultEntity.searchString` and `Address.updateDistanceAndBearing(with:)` are package-internal now, confirming those convenience members were not needed by app/test consumers outside the package.
- The next declaration-level trim is also in place: `Address.location`, `Address.geoCoordinate`, `Address.coordinates`, and `Address.entrances` are package-internal now, confirming the package can keep those address-only conveniences backend-local while the app/test cutover remains green.
- Roundabout synthesis and the `Intersection.roundabout` convenience now live app-owned again, confirming the package no longer needs to export that helper surface just to support callouts and preview flows.
- The former app-owned semantic cache/search/tile wrapper layer is gone; app-owned callers now use the narrower `SpatialDataCacheRuntime` hooks directly, and the remaining `SpatialDataDestinationEntityStore` adapter lives alongside `DestinationManager` instead of in a standalone wrapper file.
- The support-layer cleanup now also keeps `Road.bearing(maxRoadDistance:reversedDirection:)` and `Road.type` package-internal, confirming those road-shape helpers are used only within the backend/support slice rather than by app/test consumers outside the package.
- The destination/runtime adapter cleanup now routes marker selection and temporary-marker cleanup through `DataContractRegistry` contracts instead of direct app-owned `RealmReferenceEntity` calls, trims the unused `LocationDetailStoreAdapter` Realm reach-backs, and keeps `RealmReferenceEntity.markSelected` plus `RealmReferenceEntity.removeAllTemporary` package-internal again.
- Destination reference snapshot and temporary-state lookup now route through package-owned `SpatialDataCacheRuntime` closures, which removes the last app-owned direct calls to `RealmReferenceEntity.entity(byID:)` and allows `RealmReferenceEntity.setTemporary(id:temporary:)` to remain package-internal again.
- Retained-destination temporary mutation now also routes through the async `spatialWrite.setReferenceEntityTemporary(id:temporary:)` contract from `DestinationManager` and `ReferenceEntityRuntime`, which keeps the backend-side reference-entity lookup path read-only without needing a separate package-support helper.
- The app-side tile-ETag lookup now goes straight through `SpatialDataCacheRuntime.cachedTileETag(for:)`, so the old standalone `OSMTileCacheLookup` helper is gone while the existing app behavior stays unchanged.
- The backend-side reference-entity lookup path now exposes only narrow per-field closures through `SpatialDataCacheRuntime.Integration`, which removes the old `ReferenceEntitySnapshot` transport type while keeping the destination runtime adapter behavior unchanged.
- `GDASpatialDataResultEntity.nameTagLocalizationKey` is now package-internal, with the app-side auto-callout path using the narrower public `isGenericPOI` semantic helper plus `localizedName` for generic OSM tracking instead of depending on the raw localization key detail.
- `SpatialDataCache.referenceEntityByKey` is now package-internal again after the remaining app-owned destination metadata lookups moved onto the narrower runtime-backed field projections, trimming one more direct cache/entity reach-back from the public package surface.
- The remaining app-owned nearby-marker and nearby-generic-location reads now go through public `SpatialDataCacheRuntime` wrappers instead of direct `SpatialDataCache` reach-backs, which allows `SpatialDataCache.referenceEntitiesNear` and `genericLocationsNear` to be package-internal again.
- The remaining app-owned POI-key lookups now also go through `SpatialDataCacheRuntime.poi(by:)`, which allows `SpatialDataCache.searchByKey` to be package-internal again and keeps direct POI cache lookup out of the package's public surface.
- The remaining app-owned tile-data and reference/destination tile-selection reads now go through public `SpatialDataCacheRuntime` wrappers too, which allows `SpatialDataCache.tileData(for:)` and `tiles(...)` to be package-internal again.
- The remaining app-owned tile-cache lifecycle checks/mutations now also go through public `SpatialDataCacheRuntime` wrappers (`containsTile`, `tileNeedsFetching`, `replaceTile`, `extendTileExpiration`, and `expireAllTiles`), which lets `TileData.isExpired(at:)`, `refreshExpiration()`, and `expire()` stay package-internal again instead of being exported for `SpatialDataContext`.
- `SpatialDataCache.referenceEntityByEntityKey` and `referenceEntityByLocation` are now package-internal again as well; the remaining callers were already confined to backend/package-owned code, so they did not need to stay public after the app-side lookups moved behind runtime wrappers and contract surfaces.
- With the remaining app-owned reads already routed through `SpatialDataCacheRuntime`, `SpatialDataCache` itself is now package-internal rather than part of the public package surface; only test-only `@testable import SoundscapeIOSRealm` coverage still reaches it from outside the package target.
- `RealmRoute` itself and `RealmHelper.getDatabaseRealm()` are now package-internal/testable too; the sync route-persistence helper `Route.firstWaypointCoordinate(for: [RouteWaypoint])` stays public because app-owned `Route` initializers still use it when constructing persisted-route values.
- `GeocodedAddress.streetName` and `subThoroughfare` are package-internal now too; app-owned reverse-geocoder consumers already read the shared `EstimatedAddressReadData` payload instead of naming the backend-side helper class directly.
- `DirectionRange.start` / `end` are now package-internal stored state rather than exported package API, confirming external callers only need construction plus `contains(_:)`.
- `GeocodedAddress.name` / `addressLine` are now package-internal stored state while the app-facing reverse-geocoder flow keeps the narrower public `location`, `streetName`, and `subThoroughfare` access it actually uses.
- `DirectionRange.init(start:end:)` is now package-internal as well; external callers only use the higher-level `init(direction:windowRange:)` entry point.
- `GeocodedAddress.init(...)` is now package-internal too, leaving reverse-geocoder construction inside the package and test-only construction reachable through `@testable import SoundscapeIOSRealm`.
- `CLLocationCoordinate2D.coordinateBetween(coordinate:distance:)` is now package-internal too after confirming the helper had no callers outside the Realm support slice.
- `SpatialReadContract` now composes the shared route/tile read contracts directly, and the unused intermediate `RouteReadContract` / `TileReadContract` exports are removed from the public package surface now that app code no longer names them directly.
- `Road.roundabout` is no longer part of the public `Road` protocol and `RoadDirection` no longer exports `Comparable`; the package keeps those details internally for roundabout/direction ordering while the app-facing `Road` / `RoadDirection` value surface stays unchanged.
- `GeocodedAddress.location` and the unused `CLHeading.isValid` helper are now package-internal too, keeping those support conveniences available to backend code and `@testable` coverage without exporting them as package API.
- `TileData.paths` is package-internal now as well, leaving only the externally consumed tile collections (`pois`, `roads`, `intersections`) on the public tile model surface.
- `TileData.etag` is now package-internal too; the app-facing ETag lookup already goes through `SpatialDataCacheRuntime.etag(for:)`, and the follow-on audit confirmed the remaining public `TileData` members plus the current Realm CoreLocation helper surface are still needed by app-owned callers.
- `TileData.ttl` and `ttlLength` are now package-internal too; the app-owned cache lifecycle now uses narrower `isExpired()`, `refreshExpiration()`, and `expire()` helpers instead of touching the raw expiration storage directly.
- `TileData.pois`, `roads`, and `intersections` are now package-internal too; app-owned callers now use array-based `pointOfInterestEntities`, `roadEntities`, and `intersectionEntities` accessors instead of reaching the underlying Realm lists directly.
- `TileData.init(withParsedData:...)` is now package-internal too; the network layer now constructs parsed tiles through the narrower public `TileData.make(withParsedData:...)` factory.
- `GDASpatialDataResultEntity.latitude` / `longitude` and `Intersection.latitude` / `longitude` now stay package-internal behind the existing higher-level wrappers, so app-owned code keeps using `coordinate`, `location`, and `geoCoordinate` while direct raw-coordinate mutation remains backend-local or `@testable`.
- `Address.latitude`, `Address.longitude`, and `Address.searchString` are package-internal now too; the remaining app-owned troubleshooting flow now snapshots the semantic public `POI.addressCacheRecord` projection instead of reading those raw storage fields directly.
- The bespoke `SpatialDataCacheRuntime.ReferenceEntityData` snapshot bag remains gone, and the follow-on cleanup also removed the dedicated `referenceEntityPOI(byID:)` / `referenceEntityCachedAddressRecord(byID:)` helpers. The canonical domain `referenceEntity(byID:)` runtime read is now the only reference-ID-specific metadata seam; app-owned callers derive `entityKey`, `isTemp`, `nickname`, and `estimatedAddress` from `ReferenceEntity` itself and resolve POI/address behavior through generic `poi(by:)` lookup plus the existing generic-location fallback.
- Default spatial search/geocoder registration is now owned by `RealmBackend.install(...)` rather than a direct app-launch call into `SpatialDataCacheRuntime.configureDefaults()`, so that bootstrap helper can stay internal/testable even though the app and tests still rely on the same configured backend behavior.
- A follow-on app-surface cleanup is also in place: app-owned UI, haptics, nearby, and preview files that no longer name any backend/runtime-hook symbol have dropped their stale `import SoundscapeIOSRealm` lines, so the remaining direct package imports in app code are a tighter signal of real backend coupling rather than historical residue.
- The same cleanup now covers behavior-layer files that only use app-owned behavior/runtime types plus `SoundscapeIOSData`; their `SoundscapeIOSRealm` imports are gone too, leaving the remaining behavior-side imports focused on files that still explicitly reference backend symbols like `Intersection`, `ReferenceEntity`, or runtime cache hooks.
- The route presentation/import layer now follows the same rule too: app-owned files such as `RouteDetail`, `RouteLoader`, `RouteStore`, `RouteEditView`, `RouteDetailsView`, and `RouteParametersHandler` no longer import `SoundscapeIOSRealm` when they only use app-owned/shared `Route` helpers plus `DataContractRegistry` contracts.
- The app-owned location-detail and POI-table layer now follows it as well: `LocationCallout`, `EstimatedLocationDetail`, `LocationDetail`, `MarkerTableViewCellConfigurator`, and `POITableViewCellConfigurator` no longer import `SoundscapeIOSRealm` when they only use shared `ReferenceEntity` / `POI` aliases plus app-owned loading/runtime helpers.
- The same cleanup has now finished the marker-only default-exploration path too: `ExplorationGenerator` no longer imports `SoundscapeIOSRealm` because it only uses app-owned data views plus the shared `ReferenceEntity` alias, leaving the remaining default-behavior imports focused on actual backend symbols.
- The generic-POI tracking helpers used by automatic callouts now live in the app-owned POI/reference helper layer instead of inside `AutoCalloutGenerator`, which lets that behavior file drop its direct `SoundscapeIOSRealm` import while keeping the same generic-callout deduplication semantics.
- The app target now also centralizes the remaining backend model name aliases (`Intersection` and `GDASpatialDataResultEntity`) in the app-owned `ReferenceEntity.swift` helper layer, which lets intersection/preview/geocoder files drop direct `SoundscapeIOSRealm` imports when they only need those model names and not backend runtime hooks such as `SpatialDataCacheRuntime`.
- The same app-owned `ReferenceEntity.swift` hub now also centralizes the remaining non-infrastructure `SpatialDataCacheRuntime` lookup reads that still belong on the app side, so files such as `OSMServiceModel`, `ReverseGeocoderResultTypes`, `SpatialDataView`, `SecondaryRoadsContext`, `RoadAdjacentDataView`, and `DestinationManager` no longer import `SoundscapeIOSRealm` just to reach cache/runtime lookup hooks.
- The app-owned startup/install seam is now centralized too: `AppDelegate` and `AppContext` no longer name `RealmBackend` directly, and the app-owned `DataContractRegistry+RealmDefaults.swift` file now owns both the Realm bootstrap wrappers and the `RealmBackend.RuntimeIntegration.appContext(...)` adapter used during backend installation.
- `SpatialDataCacheRuntime.SpatialDataViewInputs` and `spatialDataViewInputs(...)` are package-internal again too; the app-owned data-view assembly now reads the narrower `tileData(around:radius:zoomLevel:)`, `markersNear`, and `genericLocations(near:range:)` runtime entry points directly.
- `SpatialDataCacheRuntime.TileEntities` and `tileEntities(in:)` are package-internal again too; app-owned spatial-data view assembly now reads the narrower `pointOfInterestEntities(in:)`, `roadEntities(in:)`, and `intersectionEntities(in:)` runtime entry points directly.
- `Road.supportsPreviewTraversal()` is package-internal again too; the single app-owned preview caller now uses a local helper built from the still-public `Road.type` surface instead of depending on that dedicated package convenience.
- The public reverse-geocoder runtime surface now returns shared `EstimatedAddressReadData` values instead of exporting the Realm-side `GeocodedAddress` class, which lets `GeocodedAddress` itself stay package-internal again while the app-owned callout flow keeps the same behavior.
- The standalone package `ReferenceReadContract` export is gone too; `SpatialReadContract` now composes the shared reference-read capabilities directly, and the remaining route/marker helpers plus app/test fixtures all consume that single package read-contract surface.
- The roundabout-membership helper is narrowed again too: app-owned current-roundabout tracking now uses `containsIntersection(withKey:)` instead of passing a full `Intersection`.
- The direct-`UnitTests` `SoundscapeIOSRealm` linkage experiment was reverted after simulator-backed validation exposed a `RealmCore` linker failure for that configuration, so backend coverage currently continues to rely on the app target's package cutover while the package-specific boundary checks stay focused on the app target and audited fallback-shim list.
- The package-cutover guard now also locks the remaining app-owned `#if !canImport(SoundscapeIOSRealm)` compatibility wrappers to the current audited fallback list (`MKCoordinateRegion+Extensions.swift` and `GDASpatialDataResultEntity+Distance.swift`) so new no-package shims do not creep back in unnoticed.
- `GDASpatialDataResultEntity.key` / `name` / `superCategory` / `addressLine` and `Intersection.key` now keep public read access but restrict setter reachability to backend-owned code and `@testable` coverage, confirming those raw writes were legacy setup hooks rather than real app-facing API.
- App-owned spatial-data tuning no longer imports `SpatialDataDefaults` directly, and the app-owned cache-reset path no longer rotates the cache file through `RealmHelper`; it now uses narrower `SpatialDataCacheRuntime.currentCacheFileURL()` / `rotateCacheFile()` hooks while `SpatialDataDefaults` and `RealmHelper` stay package-internal again.
- The route-detail reverse action no longer performs a synchronous `Route.object(forPrimaryKey:)` package reach-back before building a reversed route; it now loads the persisted route through `DataContractRegistry.spatialRead` inside the existing async flow and leaves `RouteDetail` initialization as the remaining app-owned sync route lookup.
- `RouteDetail` initialization no longer performs that remaining synchronous `Route.object(forPrimaryKey:)` lookup either, so the helper is now package-internal/testable-only with app-owned route-detail flows fully on async contract-backed loading.
- `RouteDataError` now lives in `SSDataContracts` instead of the Realm slice, so the backend candidate no longer needs `RouteRealmError.swift` just to expose a boundary-neutral route persistence error type.
- The address-only compatibility shim is gone too: `POI.isAddress` and `POI.addressCacheRecord` now cover the remaining app-facing semantics, which lets the app-owned `Address+Extensions.swift` bridge file disappear entirely instead of carrying package behavior in app code.

Validated on 2026-03-12:
- `bash apps/ios/Scripts/ci/run_local_ios_build_test.sh --build-only --output errors`
- `swift build --package-path apps/ios --target SoundscapeIOSRealm`
- `swift test --package-path apps/ios`
- `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`
- `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`

## Next Step
Continue shrinking the package-support/helper surface by focusing next on helper APIs that are still public only because runtime-owned files or `@testable` coverage have not moved to narrower contract-backed or runtime-backed reads yet, especially around remaining route/runtime utility entry points.
