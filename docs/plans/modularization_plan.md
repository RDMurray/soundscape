<!-- Copyright (c) Soundscape Community Contributers. -->

# Modularization Plan

Last updated: 2026-03-12

## Summary
Continue extracting shared data/domain logic into `apps/common` while keeping Realm isolated behind a stable app-facing storage boundary.
Keep `DataContractRegistry` as the iOS composition root, keep Realm implementation details under `Data/Infrastructure/Realm`, and prefer deleting compatibility seams over adding new ones.

## Scope
In scope:
- Shared domain/value/helper extraction into `apps/common`.
- App-facing data API shape and naming stability.
- Realm isolation boundaries.
- Contract behavior confidence through focused validation.
- Low-noise local validation and handoff hygiene.

Out of scope:
- New abstraction families such as DTO stacks or extra shim hierarchies.
- Parser-style seam hardening beyond clear structural boundary checks.
- Broad UI or behavior architecture work unrelated to the shared data/domain boundary.

## Current Assessment
Progress is materially good:
- `SSDataStructures`, `SSGeo`, `SSLanguage`, `SSDataDomain`, and `SSDataContracts` are extracted into `apps/common`.
- Shared language/localization helpers now live in `SSLanguage`, with iOS retaining only app-state and UI-specific localization behavior.
- Shared contract-side parameter models (`UniversalLinkParameters`, route/marker/location parameter types) now also live in `SSDataContracts`, with iOS files reduced to shims and runtime-specific extensions.
- `VectorTile` and the legacy `GDAJSONObject` parsing helper are now Swift/common types in `SSDataContracts`, with iOS retaining only CoreLocation convenience shims.
- `GeometryType`, the raw GeoJSON coordinate-shape aliases, and the shared GeoJSON coordinate parser now live in `SSDataContracts`, with iOS retaining only compatibility wrappers and app-specific GeoJSON model behavior.
- `Quadrant`, `CompassDirection`, the shared heading-to-quadrant bucketing helpers, the runtime-neutral path/centroid math, and the shared Web-Mercator projection helpers extracted from `GeometryUtils` now live in `SSGeo`, with iOS retaining only app- or Apple-framework-specific geometry wrappers.
- `POI`, `GenericLocation`, `SuperCategory`, portable POI equality/matching, portable filter/sort/queue constructors and generic array-query helpers, and the primary/secondary POI typing abstractions now live in `SSDataDomain`, with iOS retaining Realm keys plus CoreLocation and glyph/audio extensions only.
- `DataContractRegistry` is the app-facing data ingress.
- Default backend installation is centralized and guarded.
- The retired sync-store seam has been removed from `apps/ios/GuideDogs/Code` and `apps/ios/UnitTests`.

Current extraction decision:
- `apps/common` remains the portable core for domain models, geo types, storage contracts, and runtime-neutral contract-side parameter models.
- `DataContractRegistry` remains the single composition root in `apps/ios`; do not force it into the portable core.
- `apps/ios/Package.swift` is now a real local `SoundscapeIOS` package, and `SoundscapeIOSData` is already consumed by the app and unit-test targets; it should hold only iOS-specific bridge/support modules that sit above `apps/common`, not runtime-neutral code that belongs in `apps/common`.
- `apps/ios/Package.swift` now also contains the first physical `SoundscapeIOSRealm` target/product around the audited Realm backend/support slice, currently compiled in Swift 5 mode with concurrency diagnostics left as warnings while the extraction is still shedding app-era assumptions.
- Realm replacement readiness now depends on two things: continuing pure-type extraction into `apps/common`, and eliminating non-infrastructure dependencies on Realm-backed entities/caches in favor of contracts plus shared value types.
- The first package extraction attempt proved that the audited Realm slice was structurally backend-ready but not yet SwiftPM-ready as a physical product: the current package boundary is now explicit as `20` backend-ready Realm files, `3` runtime-owned exclusions, and `8` package-support helpers, with the support layer now using stable file names instead of temporary `RealmPackage*` naming.
- Use `docs/plans/artifacts/2026-03-11-realm-readiness-audit.md` for the historical readiness audit and `docs/plans/artifacts/2026-03-11-realm-backend-candidate.md` for the current physical package boundary/checker state.

Local evidence as of 2026-03-10:
- `RealmSwift` imports outside `Data/Infrastructure/Realm/**`: `0`
- `SpatialDataCache` usage outside `Data/Infrastructure/Realm/**`: `0`
- `RealmHelper` usage outside `Data/Infrastructure/Realm/**`: `0`
- `RealmSpatial*Contract()` construction outside registry/tests: `0`
- Residual sync-store seam symbols in app/test Swift sources: `0`
- `spatialReadCompatibility` / `spatialWriteCompatibility` references: `0`

Plan sanity assessment:
- The north star is still correct after broadening beyond storage cleanup: shared domain/contracts/helpers in `apps/common`, `DataContractRegistry` as the iOS composition root, and Realm kept infrastructure-local.
- The previous plan had become too historical and noisy. It is now trimmed to current status, current rules, and current next steps.
- The main design choice is now settled: prefer portable common modules plus an iOS app composition root, with a narrowly-scoped iOS bridge package for the Apple-framework shims that do not belong in `apps/common`.

## Current Status
Completed:
- Common data modules are extracted and tested in `apps/common`.
- `SSLanguage` is extracted with package-owned localization resources and iOS compatibility shims.
- In-memory contract parity is complete.
- Structural boundary checks are active and currently green.
- Sync-store compatibility registry/shim reintroduction is structurally blocked and absent from app/test code.
- App-layer `RealmHelper` usage is now zero.
- `DataContractRegistry` no longer constructs Realm adapters directly; Realm default installation is now owned from infrastructure and bootstrapped explicitly by app/test setup.
- Shared route/marker/location parameter models, `UniversalLinkParameters`, and universal-link path/version/component value types now live in `apps/common/Sources/SSDataContracts`; iOS serialization files retain only runtime-specific behavior.
- `VectorTile` and `GDAJSONObject` now live in `apps/common/Sources/SSDataContracts`; the Objective-C `GDAJSONObject` bridge has been removed from the iOS target.
- `GeometryType`, the raw GeoJSON coordinate-shape aliases, and `GeoJSONGeometryParser` now live in `apps/common/Sources/SSDataContracts`; `GeometryUtils` and `GeoJsonGeometry` now delegate to the shared parser while retaining only iOS compatibility behavior.
- Imported `LocationParameters` entity materialization now routes through `DataContractRegistry.spatialMaintenanceWrite.materializePointOfInterest(from:)`; the serialization layer no longer calls `GDASpatialDataResultEntity.addOrUpdateSpatialCacheEntity(...)` directly.
- Marker and route serialization now resolve persisted marker data through async `DataContractRegistry.spatialRead` lookups instead of synchronous `LocationDetailStoreAdapter` access, and route sharing serializes from already-loaded `RouteDetail` data rather than re-querying persistence synchronously for share payloads.
- Marker serialization now gets OSM share-entity metadata through a protocol-based POI capability implemented by the Realm OSM entity type, instead of directly casting to `GDASpatialDataResultEntity` from the serialization layer.
- `LocationDetail.updateLastSelectedDate()` now goes through boundary-neutral `DataContractRegistry.spatialWrite` selection APIs instead of direct `LocationDetailStoreAdapter` selection writes.
- Database/cache-backed `RouteDetail` waypoint hydration now resolves through async `DataContractRegistry.spatialRead` lookups, `RouteStore` forwards those async updates into SwiftUI, and route-list sharing now fetches the domain `Route` value directly instead of assuming a freshly-created `RouteDetail` is synchronously hydrated.
- Route first-waypoint fallback coordinate helpers and imported-route waypoint comparison now use marker IDs/imported `ReferenceEntity` coordinates directly instead of materializing sync `LocationDetail` values, and `LocationDetail` also has an async `load(entityId:)` path through `DataContractRegistry.spatialRead`.
- `RouteWaypoint.asLocationDetail` and the deprecated sync `LocationDetail` marker/entity ID initializers have been removed; persisted detail loading now goes through the async `LocationDetail.load(...)` entry points.
- Search/nearby/home/current-location detail construction now has async `LocationDetail.load(entity:)` / `load(location:)` builders that pre-resolve matching markers through `DataContractRegistry.spatialRead`, and the first migrated controllers now use those builders before presenting detail/action flows.
- The remaining production edit/import/tutorial/cell-configuration `LocationDetail` callers now resolve marker-aware state through async contract-backed loads, POI table cells refresh marker presentation/accessibility with reuse-safe async updates instead of sync adapter lookups, and destination-key matching no longer queries the sync store when a marker has already been resolved on the detail.
- The deprecated sync `LocationDetail.init?(markerId:)` / `init?(entityId:)` compatibility loaders have been removed, and the last preview call site now constructs its sample marker detail without those sync seams.
- `Quadrant`, `CompassDirection`, the heading-to-quadrant bucketing math, the portable path/centroid helpers, and the shared Web-Mercator projection/closest-edge/polygon-containment helpers now live in `apps/common/Sources/SSGeo`; iOS call sites use the shared helpers, the former helper files are reduced to compatibility aliases, and `GeometryUtils`/`VectorTile` now bridge only the remaining compatibility-specific pieces.
- `POI`, `SelectablePOI`, `MatchablePOI`, `GenericLocation`, `SuperCategory`, portable POI matching/equality helpers, shared filter/sort/queue helpers, and the shared `PrimaryType`/`SecondaryType`/`Typeable` abstractions now live in `apps/common/Sources/SSDataDomain`; iOS files retain only Realm keys plus CoreLocation and presentation-specific shims/extensions.
- `DistanceFormatter`, `DistanceUnit`, `LanguageFormatter`, `PostalAbbreviations`, `Direction`, `CardinalDirection`, `CodeableDirection`, and portable locale/bundle helpers now live in `apps/common/Sources/SSLanguage`; iOS now imports `SSLanguage` directly for portable types and retains only app-locale/app-context composition wrappers plus UI localization behavior.
- The duplicated shared distance/direction/locale-helper string entries have been removed from `apps/ios/GuideDogs/Assets/Localization/**`; those lookups now resolve from `SSLanguage` resources.
- Shared intersection/roundabout road-name phrases and beacon-detail street-address summary phrases also now live in `apps/common/Sources/SSLanguage`; iOS callers route through the shared helpers and the duplicated asset entries have been removed from `apps/ios/GuideDogs/Assets/Localization/**`.
- Shared cardinal-movement phrase families (`directions.traveling.*`, `directions.facing.*`, `directions.heading.*`, and `directions.along.*`) also now live in `apps/common/Sources/SSLanguage`; iOS location callouts route through the shared helpers and the duplicated asset entries have been removed from `apps/ios/GuideDogs/Assets/Localization/**`.
- Shared named-location and junction-summary phrase families (`directions.nearest_road_name_*`, `directions.poi_name_*`, `directions.intersection_with_name*`, and `directions.roundabout_with_exits*`) also now live in `apps/common/Sources/SSLanguage`; iOS location callouts route through the shared helpers and the duplicated asset entries have been removed from `apps/ios/GuideDogs/Assets/Localization/**`.
- The localization validator now checks both the iOS app bundle and `apps/common/Sources/SSLanguage/Resources`, and fails if `SSLanguage`-owned helper keys are duplicated back into the iOS app assets.
- The `GuideDogs` app target and `UnitTests` target now consume `SoundscapeIOSData` as a real local package dependency; the old bridge-source files are no longer compiled directly into those targets, and `SuperCategory.swift` stays app-owned only for glyph/presentation mapping on top of the shared/package type.
- Realm-backed default write/maintenance adapters no longer reach back into `DataContractRegistry` directly: the registry now rebuilds those defaults from the active `spatialRead` contract, route distance sorting receives its read dependency from the caller, and Apple geocoder rate-limit telemetry now flows through `RealmBackendSupportRuntime`.
- Route persistence inside the Realm backend no longer depends on `LocationDetail`/`RouteDetail`-driven conversions: imported marker persistence now derives directly from `RouteWaypoint` plus `ReferenceEntity` data, first-waypoint fallback coordinates resolve from imported `ReferenceEntity` values, and the backend-owned `Route+Realm.swift` overload that accepted `[LocationDetail]` has been removed.
- Realm replaceability readiness is now explicitly audited: the caller boundary is largely clean, the Realm backend inventory no longer has mixed files, and the remaining extraction work is to choose the first backend target/package boundary around the `20` backend-ready files while keeping runtime/composition files such as `SpatialDataContext.swift` in `apps/ios`; the current classification lives in `docs/plans/artifacts/2026-03-11-realm-readiness-audit.md`.
- Route add/update/delete notifications and telemetry, cache-reset marker-removal notifications and telemetry, and migration-failure telemetry now dispatch through runtime integrations configured from `AppContext`/`AppDelegate` instead of directly from `Route+Realm.swift`, `RealmSpatialWriteContract.swift`, and `RealmMigrationTools.swift`.
- `GDASpatialDataResultEntity.swift` is now backend-ready again: its debug quick-look user-location hook moved into an iOS-only extension/runtime seam, and the unused `SpatialDataEntity` path was removed from `DataRuntimeProviderRegistry`.
- `RealmReferenceEntity.swift` no longer directly depends on `GDATelemetry`, `NotificationCenter`, or `NSUserActivity` for marker add/edit/remove flows; those side effects now dispatch through `ReferenceEntityRuntime`.
- `Intersection.swift` no longer directly depends on `GDATelemetry`; duplicate-intersection warning telemetry now dispatches through `IntersectionRuntime`, and the readiness audit now classifies the file as backend-ready (`12` backend-ready, `5` mixed, `3` runtime-owned).
- `RealmSpatialWriteContract.swift` is now backend-ready again: cache-reset destination clearing and marker-removal runtime side effects moved behind `RealmReferenceEntity.removeAllForCacheReset()`, and the readiness audit now stands at `13` backend-ready files, `4` mixed files, and `3` runtime-owned files.
- `Route+Realm.swift` is now backend-ready again: route add/update/delete paths delegate cloud sync, notifications, and active-route mutation handling through semantic `RouteRuntime` operations, and the readiness audit now stands at `14` backend-ready files, `3` mixed files, and `3` runtime-owned files.
- `SpatialDataCache.swift` is now backend-ready again: the bootstrap and reverse-geocoder entry points now route through `SpatialDataCacheRuntime` from app-side composition code, and the readiness audit now stands at `15` backend-ready files, `2` mixed files, and `3` runtime-owned files.
- `RealmRoute.swift` is now backend-ready again: `RouteRuntime`, route notification names, and the route-active UI/runtime helper now live outside the backend file, and the readiness audit now stands at `16` backend-ready files, `1` mixed file, and `3` runtime-owned files.
- `RealmReferenceEntity.swift` is now backend-ready again: `ReferenceEntityRuntime` now lives in app-side code, marker add/update/remove/cache-reset flows dispatch through semantic runtime helpers, and the readiness audit now stands at `17` backend-ready files, `0` mixed files, and `3` runtime-owned files.
- The first backend target/package candidate is now explicitly defined in `docs/plans/artifacts/2026-03-11-realm-backend-candidate.md`: the candidate includes the `20` backend-ready Realm files, excludes the `3` runtime-owned files, and now owns its runtime-hook declarations in `RealmBackendHooks.swift`.
- Those backend candidate hook declarations now live in backend-owned file `apps/ios/GuideDogs/Code/Data/Infrastructure/Realm/RealmBackendHooks.swift`, and `SecondaryRoadsContext` now lives in `apps/common/Sources/SSDataDomain/SecondaryRoadsContext.swift`, so the candidate no longer depends on any app-side support file.
- The backend-boundary prototype is now executable with backend-owned runtime hooks only: `SpatialDataDefaults.swift` now lives with the backend candidate files, `SecondaryRoadsContext` is portable common code, `SpatialDataMigration` now resolves directly through `RealmMigrationTools`, and `check_realm_backend_candidate.sh` now enforces the current hook ownership plus exact hook usage and forbidden runtime-global references.
- App/runtime startup now talks to Realm through backend-owned installer surface `RealmBackend`: `AppDelegate` uses it for launch-time migration and `AppContext` uses it for default contract installation plus runtime-hook wiring, so startup no longer names individual Realm adapters or hook types directly.
- The last non-backend production preview reach-back to `RealmReferenceEntity.sample` is removed, and the hook declarations now live inside the backend candidate; the remaining non-backend production Realm touchpoints are the startup-only `RealmBackend` entrypoints.
- The preview/destination/location-detail adapters that were still living in Realm contract files now live in app-side `SpatialDataRuntimeEntrypoints.swift`: `RoadAdjacentDataStoreAdapter`, `SpatialDataDestinationEntityStore`, `LocationDetailStoreAdapter`, and the `Road` intersection extension no longer inflate the backend candidate's package-extraction dependency surface.
- The compile-boundary audit now has cleaner signal because the remaining backend candidate files explicitly import the shared modules they already depend on (`SSDataContracts`, `SSDataDomain`), reducing standalone extraction noise to the genuinely iOS-only geometry/search support types.
- The remaining geometry/search support cluster now lives adjacent to the backend under `apps/ios/GuideDogs/Code/Data/Infrastructure/Realm/Support`, and the backend/support slice no longer reaches app-global localization/logging/network helpers directly; those calls now flow through `RealmBackendSupportRuntime` configured from `RealmBackend.install(with:)`.
- Replaced the dummy `apps/ios/Package.swift` manifest with a real local `SoundscapeIOS` package and added the first `SoundscapeIOSData` product, which currently packages the iOS-only CoreLocation/data bridge shims that sit above `apps/common` and below the future backend split.
- Removed the redundant app-owned `Road` extension from `SpatialDataRuntimeEntrypoints.swift`, so road-intersection lookup now resolves through the package's own `GDASpatialDataResultEntity: Road` conformance and `SpatialDataCache.intersections(forRoadKey:)` / `intersection(forRoadKey:atCoordinate:)` are package-internal again.
- Demoted the async `Route.firstWaypointCoordinate(for: [RouteWaypoint], using:)` overload back to package-internal after confirming the app still legitimately needs the sync `[RouteWaypoint]` overload through its app-owned `Route` convenience shim.
- Rewired app-owned destination marker selection and temporary-marker cleanup through `DataContractRegistry.spatialWrite` / `spatialMaintenanceWrite`, removed the unused `LocationDetailStoreAdapter` methods that still called concrete `RealmReferenceEntity` helpers directly, and demoted `RealmReferenceEntity.markSelected` plus `RealmReferenceEntity.removeAllTemporary` back to package-internal scope.

In progress:
- Keep app-level storage usage readable, contract-first, and free of direct Realm object-model dependencies.
- Adopt `SoundscapeIOSData` as the shared bridge surface for app and backend extraction work, then cut the first physical backend product once the remaining app-owned seams are removed.
- Close remaining migration steps in small validated slices.

Known non-blocking local full-suite failures:
- `AudioEngineTest.testDiscreteAudio2DSimple`
- `AudioEngineTest.testDiscreteAudio2DSeveral`

## Boundary Rules
1. No `RealmSwift` imports outside `Data/Infrastructure/Realm/**`.
2. No global sync-store compatibility registry or equivalent seam reintroduction.
3. No non-registry/non-test `RealmSpatial*Contract()` construction.
4. No app-facing Realm model types in `Data/Contracts`.
5. Keep cloud marker dispatch value-shaped (`MarkerParameters` updates, marker-ID deletes) unless a concrete production caller requires something else.
6. Keep `DataContractRegistry` as the single composition root; do not add a second registry layer for modularization.
7. Prefer moving runtime-neutral value types into `apps/common` and keep iOS-specific composition/runtime code in `apps/ios`; use the local `SoundscapeIOS` package only for iOS-specific bridge/support modules, not as a substitute for `apps/common`.

## Validation Snapshot
Preferred local workflow:
1. `bash apps/ios/Scripts/ci/run_local_validation.sh -- --output quiet`
2. `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`
3. Refresh dependency analysis only when dependency shape meaningfully changes.

Latest local results on 2026-03-12:
- `swift test --package-path apps/ios`: passed, `3` tests, `0` failures.
- `bash apps/ios/Scripts/ci/check_spatial_data_cache_seam.sh`: passed.
- `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`: passed.
- `bash apps/ios/Scripts/ci/run_local_ios_build_test.sh --build-only --output quiet`: passed.
- `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`: passed, `65` tests, `0` failures.
- `xcodebuild test-without-building -workspace apps/ios/GuideDogs.xcworkspace -scheme Soundscape -derivedDataPath /tmp/soundscape-modularization-dd -destination 'platform=iOS Simulator,id=7FBB0420-3968-4598-8DA4-B57D4B60A404' -only-testing:UnitTests/DataRuntimeProviderDispatchTests`: passed, `10` tests, `0` failures.
- `bash apps/ios/Scripts/ci/run_local_validation.sh -- --output quiet`: boundary scripts green, iOS build-for-testing passed, full-suite test phase reached only the two known non-blocking `AudioEngineTest` failures.

## Milestone Status
### Milestone A: Reset and Guardrail Simplification
Status: Completed

Outcome:
- The plan is reset around high-signal structural rules instead of speculative seam permutations.
- Validation defaults are low-noise.

### Milestone B: API Surface Consolidation
Status: In progress

Remaining focus:
- Keep app-facing call sites stable and readable.

### Milestone C: Portable Contract-Type Extraction
Status: In progress

Remaining focus:
- Continue moving runtime-neutral contract-side value types into `apps/common/Sources/SSDataContracts`.
- Keep iOS-specific associated types and runtime resolution helpers in `apps/ios` until they are genuinely portable.

### Milestone D: Behavior Confidence and Closure
Status: In progress

Remaining focus:
- Keep targeted data suites reliable.
- Keep the boundary scripts green while closing the remaining Realm replaceability cleanup slices.

## Recent Completed Work
- Removed the retired sync-store seam from app and unit-test code, aligned the boundary scripts to enforce that state, and kept Realm confined to infrastructure-owned implementations and installers.
- Moved the remaining portable route/marker/location/universal-link contract-side value models into `SSDataContracts`, including universal-link path/version/component parsing types, while leaving only runtime managers/handlers in `apps/ios`.
- Rewrote `GDAJSONObject` in Swift, moved it and `VectorTile` into `SSDataContracts`, and reduced the iOS helper surface to CoreLocation bridge overloads.
- Moved `GeometryType`, the raw GeoJSON coordinate-shape aliases, and the shared `GeoJSONGeometryParser` into `SSDataContracts`, rewired `GeometryUtils` and `GeoJsonGeometry` to delegate to the shared parser, and added focused contract tests for the extracted GeoJSON surface.
- Added `materializePointOfInterest(from:)` to the maintenance-write contract, implemented it in the Realm adapter, and routed `LocationParameters.fetchEntity` through `DataContractRegistry` instead of direct serialization-layer cache writes.
- Converted marker and route serialization onto async contract-backed reads: `MarkerParameters` marker/entity lookups now use `DataContractRegistry.spatialRead`, route backup/share parameter assembly now uses async contract resolution, and share-document payloads build directly from loaded `RouteDetail` data where that avoids persistence round-trips.
- Replaced the remaining direct `GDASpatialDataResultEntity` cast in marker serialization with a protocol-based entity-parameter capability owned by the OSM Realm entity type, so serialization no longer depends on that infrastructure class by name.
- Added boundary-neutral selection-write APIs to `SpatialWriteContract`, implemented them in the Realm backend, updated contract tests/mocks, and routed `LocationDetail.updateLastSelectedDate()` through `DataContractRegistry` instead of `LocationDetailStoreAdapter`.
- Reworked `RouteDetail` so database/cache-backed waypoint loading goes through async contract reads rather than `RouteWaypoint.asLocationDetail`, updated `RouteStore`/`RouteEditView` to handle async detail hydration, and changed route-list sharing to fetch the route value directly before presenting the share controller.
- Removed the remaining production uses of `RouteWaypoint.asLocationDetail` from first-waypoint coordinate fallback and imported-route comparison, changed recent-callout history lookup to use `LocationDetail.entity` rather than `source.entity`, and added `LocationDetail.load(entityId:)` so entity-key based detail loading also has an async contract-first path.
- Deleted the now-unused `RouteWaypoint.asLocationDetail` compatibility property/array helper and later removed the deprecated sync `LocationDetail.init?(markerId:)` / `init?(entityId:)` loaders entirely once the remaining preview path had a direct replacement.
- Added async `LocationDetail.load(entity:)` and `LocationDetail.load(location:)` builders that hydrate matching marker state through `DataContractRegistry`, updated the first search/nearby/home/current-location controller flows to use them, and added regression coverage for entity-based generic-location marker resolution.
- Migrated additional production `LocationDetail` construction paths onto the async builders: search waypoint/result selection, current-location user actions, beacon destination resolution/edit flows, marker-parameter fetch resolution, NaviLens handoff, and markers/routes accessibility-action handling now call `LocationDetail.load(entity:)` / `load(location:)` instead of direct sync construction.
- Migrated the remaining production edit/import/tutorial/configuration call sites onto async marker-aware `LocationDetail` loads, rewired POI table cells to update marker/accessibility state through reuse-safe async refresh instead of sync adapter lookups, removed the last synchronous `MarkerEditViewRepresentable(entity:...)` convenience entry point, and trimmed the destination-key lookup fallback inside `LocationDetail`.
- Removed the remaining internal `LocationDetail` sync fallbacks by dropping `Source.entity`/`referenceEntity(source:)` storage lookups, moving closest-location resolution onto `LocationDetail`, and updating route/tour guidance to rely on the detail's async-resolved entity/marker state instead of re-querying Realm-backed adapters.
- Rewired the remaining `WaypointAddList` preview to construct its sample marker detail directly and removed the deprecated sync `LocationDetail` marker/entity ID loaders, leaving no callers on those sync entry points.
- Audited every file under `Data/Infrastructure/Realm/**`, recorded the current backend-ready vs mixed vs runtime-owned classification in `docs/plans/artifacts/2026-03-11-realm-readiness-audit.md`, and fixed the first runtime-decoupling slice by replacing the `DataRuntimeProviderRegistry` chokepoints in `RealmRoute.swift` and `RealmReferenceEntity.swift` with explicit `RouteRuntime` / `ReferenceEntityRuntime` integrations configured from `AppContext`.
- Moved route write notifications/telemetry, cache-reset marker-removal notifications/telemetry, and migration-failure telemetry behind `RouteRuntime`, `ReferenceEntityRuntime`, and `RealmMigrationRuntime`, so the targeted Realm files no longer depend on `NotificationCenter` or `GDATelemetry` directly for that side-effect slice.
- Moved `GDASpatialDataResultEntity`'s debug quick-look runtime hook out of the Realm entity file into an iOS extension, removed the now-unused `SpatialDataEntity` provider path from `DataRuntimeProviderRegistry`, and reclassified the core Realm entity file as backend-ready.
- Moved marker add/edit/remove telemetry, notifications, and save-marker user-activity dispatch out of `RealmReferenceEntity.swift` and behind `ReferenceEntityRuntime`, leaving the remaining mixed surface focused on cloud sync, destination mutation, callout-history cleanup, and event dispatch.
- Moved `Intersection.swift`'s duplicate-intersection telemetry warning behind `IntersectionRuntime`, configured that runtime from `AppContext`, added dispatch coverage, and reclassified the file as backend-ready in the audit.
- Moved `SpatialDataCache.swift`'s geocoder no-results telemetry behind `SpatialDataCacheRuntime`, configured that runtime from `AppContext`, added dispatch coverage, and narrowed the file's remaining mixed status to bootstrap/composition hooks only.
- Moved cache-reset destination-clearing and marker-removal runtime dispatch out of `RealmSpatialWriteContract.swift` and behind `RealmReferenceEntity.removeAllForCacheReset()`, added regression coverage for the maintenance-write runtime path, and reclassified the contract adapter as backend-ready in the audit.
- Moved route add/update/delete cloud-sync, notification, and active-route mutation sequencing behind semantic `RouteRuntime` helpers, added dispatch coverage for the composed runtime operations, and reclassified `Route+Realm.swift` as backend-ready in the audit.
- Moved the search bootstrap and reverse-geocoder composition entry points out of `SpatialDataCache.swift` and onto `SpatialDataCacheRuntime`-backed app-side wrappers, extended runtime dispatch coverage for those lookups, and reclassified `SpatialDataCache.swift` as backend-ready in the audit.
- Moved `RouteRuntime`, route-notification names, and the route-active UI/runtime helper out of `RealmRoute.swift` into app-side code so the backend file is model/mapping-only, and reclassified `RealmRoute.swift` as backend-ready in the audit.
- Moved `ReferenceEntityRuntime` out of `RealmReferenceEntity.swift` into app-side runtime code, routed marker add/update/remove/cache-reset sequencing through semantic runtime helpers, added dispatch coverage for those composed marker operations, and reclassified `RealmReferenceEntity.swift` as backend-ready in the audit.
- Defined the first backend target/package candidate in `docs/plans/artifacts/2026-03-11-realm-backend-candidate.md` and added `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh` to keep the `20` backend-ready Realm files, the `3` runtime-owned exclusions, and the backend-owned runtime hooks aligned.
- Split `SpatialDataMigration`, `RouteRuntime`, and `ReferenceEntityRuntime` out of `SecondaryRoadsContext.swift` into dedicated boundary file `RealmBackendHooks.swift`, updated the backend-candidate checker to treat that file as the hook surface source of truth, and kept the backend/runtime-owned boundary stable while the prototype tightened.
- Split the remaining unrelated host-file content away from the prototype boundary by moving spatial bootstrap/reverse-geocoder/preview entry points into `SpatialDataRuntimeEntrypoints.swift`, moving `SpatialDataDefaults.swift` into the backend candidate set, and tightening `check_realm_backend_candidate.sh` so the prototype now enforces its exact hook ownership and blocks new runtime-global reach-backs.
- Moved `SecondaryRoadsContext` into `apps/common/Sources/SSDataDomain` with the iOS app retaining only the localized-name extension, then moved `RealmBackendHooks.swift` into `Data/Infrastructure/Realm` so the backend candidate no longer depends on any app-side support file.
- Collapsed the empty `SpatialDataMigration` wrapper back into `RealmMigrationTools.migrateIfNeeded()`, so the backend-candidate support surface now consists only of `RouteRuntime` and `ReferenceEntityRuntime`.
- Added backend-owned installer file `RealmBackend.swift`, moved launch-time migration and runtime/default-contract wiring behind that installer, and reduced app startup to a single Realm entrypoint in `AppDelegate` plus a single Realm installation call in `AppContext`.
- Replaced the `WaypointAddList` preview's direct `RealmReferenceEntity.sample` construction with portable sample data so non-backend production code no longer reaches Realm entities outside the startup seam.
- Moved the preview/destination/location-detail adapters and the `Road` intersection extension out of `RealmSpatialReadContract.swift` / `RealmSpatialWriteContract.swift` and into `SpatialDataRuntimeEntrypoints.swift`, then tightened `check_realm_backend_candidate.sh` to block those app adapters from drifting back into backend-owned files.
- Added explicit shared-module imports to the remaining backend-candidate files (`RealmSpatialReadContract.swift`, `RealmSpatialWriteContract.swift`, `SpatialDataCache.swift`, and `TileData.swift`) so the standalone extraction audit now reports only true iOS-only support dependencies instead of same-target import leakage.
- Moved the remaining geometry/search support files needed by the backend candidate (`GeoJsonFeature`, `GeoJsonGeometry`, `Geocoder`/`GeocodedAddress`, search providers, `Road`/`RoadDirection`, `DirectionRange`, and the CoreLocation bridge helpers) under `Data/Infrastructure/Realm/Support`, rewired the candidate/support slice away from app-global localization/logging/network helpers through `RealmBackendSupportRuntime`, and replaced the last `GeometryUtils` reach-backs in backend-ready files with shared `SSGeo`/`SSDataContracts` helpers.
- Re-ran the low-noise validation flow after those boundary reductions: `swift test --package-path apps/common`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet` are all currently green on the local `iPhone 17 Pro (iOS 26.2)` simulator.
- Replaced the dummy `apps/ios/Package.swift` manifest with a real `SoundscapeIOS` local package and landed the first `SoundscapeIOSData` bridge target so future backend extraction work has a concrete iOS-specific package surface to build on.
- Wired `SoundscapeIOSData` into the `GuideDogs` app and `UnitTests` targets, removed the old bridge files from direct target compilation, restored `SuperCategory.swift` to the app target as a presentation-only glyph extension, and kept the package platform aligned with the app's iOS 14 deployment floor.
- Removed the backend candidate's direct `DataContractRegistry` read-backs and direct geocoder telemetry dependency by injecting `spatialRead` into the Realm write adapters, regenerating default write adapters from the registry's active read contract, passing route-sort reads in from app/test callers, and adding a support-runtime callback for Apple geocoder rate-limit tracking.
- Moved default Realm-contract installation fully back to the app-side `configureWithRealmDefaults()` seam, removed the backend-owned registry-install step from `RealmBackend.install(with:)`, and eliminated the backend candidate's remaining `LocationDetail`/`RouteDetail` persistence coupling from `Route+Realm.swift`, `RealmRoute.swift`, and `RealmSpatialWriteContract.swift`.
- Moved `Quadrant`, `CompassDirection`, and the heading-to-quadrant bucketing helpers into `SSGeo`, replaced the `SpatialDataView`-owned heading helper logic with the shared API, and reduced the iOS helper files to compatibility aliases.
- Moved the runtime-neutral `GeometryUtils` path/bearing/interpolation/centroid math into `SSGeo`, left `GeometryUtils` in `apps/ios` as the Apple-framework bridge for polygon/VectorTile-specific work, and added focused `SSGeo` test coverage for the extracted path helpers.
- Moved the shared Web-Mercator projection, closest-edge, and polygon-containment math into `SSGeo`, rewired `VectorTile` and `GeometryUtils` to delegate to those shared helpers, and restored the legacy two-point containment behavior covered by the iOS unit tests.
- Moved the shared POI/domain helper surface into `SSDataDomain`: `POI`, `GenericLocation`, `SuperCategory`, type/filter/sort/queue/query helpers, and generic `[POI]` array helper logic now live in `apps/common`, while iOS retains only Realm keys, CoreLocation bridges, quadrant-specific wrappers, and presentation mapping.
- Kept `DataContractRegistry` as the single iOS composition root and moved default Realm installation behind infrastructure-owned setup (`configureWithRealmDefaults()`).
- Renamed the stable-target doc to `docs/plans/data_modularization_north_star.md` so it matches the broader shared-domain extraction work and future Android goal.
- Revalidated targeted modularization coverage with simulator-backed local runs.
- Added the first physical `SoundscapeIOSRealm` library target/product to `apps/ios/Package.swift`, wired it to the audited Realm root plus `Realm/Support`, restored the app-shaped typed contract aliases/package-only helper shims that the standalone package build still needed, and got `swift build --package-path apps/ios --target SoundscapeIOSRealm` green under Swift 5 mode with warning-only concurrency diagnostics.
- Wired `SoundscapeIOSRealm` into the `Soundscape` app target and `UnitTests`, removed the audited Realm source files from direct app-target compilation, reconciled the remaining package-visible backend/runtime support surface, and got `bash apps/ios/Scripts/ci/run_local_ios_build_test.sh --build-only --output errors`, `swift test --package-path apps/ios`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet` green with Swift 5 mode still intentional and warnings non-blocking.
- Tightened the first post-cutover `SoundscapeIOSRealm` surface by making `ReferenceEntityRuntime` internal/testable-only again, introducing the app-facing `RealmBackend.AddedReferenceEntityType` bridge for marker-add telemetry callbacks, and demoting the runtime-integration closure storage (`RealmBackend.RuntimeIntegration` and `RealmBackendSupportRuntime.Integration`) from mutable public API to construction-only state behind their public initializers.
- Stabilized the helper-only subset of the former `RealmPackage*` layer by renaming those files to normal package helper names (`Roundabout.swift`, `SecondaryRoadsContext.swift`, `Array+Extensions.swift`, `MKCoordinateRegion+Extensions.swift`, and `SpatialDataEntityDebugRuntime.swift`) while keeping the remaining package-support logic behaviorally unchanged.
- Renamed the last temporary package bridge filenames to stable package support names (`RealmContracts.swift` and `RealmPOISupport.swift`), so the remaining extraction work can focus on reducing helper/API scope rather than filename-level compatibility shims.
- Split the stable package-facing contract surface in `RealmContracts.swift` away from backend-only route/marker convenience helpers in new file `RealmContractSupport.swift`, so follow-on cleanup can trim helper scope without muddying the public package API declaration file.
- Trimmed the first declaration-level leaks after that split by demoting `GDASpatialDataResultEntity.searchString` and `Address.updateDistanceAndBearing(with:)` from public package API to package-internal helpers inside `RealmPOISupport.swift`; validation stayed green, confirming those members were not needed cross-module.
- Trimmed the next `RealmPOISupport.swift` declaration leaks by demoting `Address.location`, `Address.geoCoordinate`, `Address.coordinates`, and `Address.entrances` to package-internal helpers; app/test validation stayed green, confirming the `SoundscapeIOSRealm` package did not need to export those address-only conveniences.
- Trimmed the next package-support leak by demoting `Roundabout.init?(intersection:)` to package-internal while keeping the externally used `Roundabout` accessors/methods public; validation stayed green, confirming app code only needs the derived `Intersection.roundabout` entry point rather than direct construction.
- Trimmed the next `Road` helper leaks by demoting `Road.bearing(maxRoadDistance:reversedDirection:)` and `Road.type` to package-internal helpers; validation stayed green, confirming those road-shape helpers are only needed inside the Realm package/support layer.
- Removed the redundant app-owned `Road` protocol extension from `SpatialDataRuntimeEntrypoints.swift` and demoted `SpatialDataCache.intersections(forRoadKey:)` plus `intersection(forRoadKey:atCoordinate:)` back to package-internal helpers, keeping road-intersection reach-backs inside `SoundscapeIOSRealm` instead of app-owned compatibility glue.
- Demoted the async `Route.firstWaypointCoordinate(for: [RouteWaypoint], using:)` helper to package-internal while keeping the sync overload public for the app-owned `Route` shim, trimming one more package-only route-persistence entry point without breaking app call sites.
- Added contract-backed temporary-marker mutation helpers (`setReferenceEntityTemporary`, `removeTemporaryReferenceEntities`), rewired `SpatialDataDestinationEntityStore` to use those contracts for marker selection and temporary cleanup, removed the unused `LocationDetailStoreAdapter` Realm reach-backs, and demoted `RealmReferenceEntity.markSelected` plus `RealmReferenceEntity.removeAllTemporary` once app/test consumers no longer needed them public.
- Added package-owned `ReferenceEntityLookup` and `ReferenceEntitySnapshot`, rewired the remaining destination-runtime lookup/temp-state reads in `SpatialDataRuntimeEntrypoints.swift` through that package surface instead of direct app-owned `RealmReferenceEntity.entity(byID:)` calls, and demoted `RealmReferenceEntity.entity(byID:)` plus `RealmReferenceEntity.setTemporary(id:temporary:)` back to package-internal scope while keeping the backend-candidate inventory/checker aligned.
- Added async temporary-reference creation APIs to `SpatialWriteContract`, rewired `SpatialDataDestinationEntityStore` to create temporary destinations through `DataContractRegistry.spatialWrite` instead of direct app-owned `RealmReferenceEntity.add(...)` calls, and demoted the async `RealmReferenceEntity.add(entityKey:using:)` / `add(location:using:)` helpers back to package-internal scope. Validation stayed green with `swift test --package-path apps/common -q`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- Replaced the preview-only Realm bootstrap in `Samplable.swift` with an app-owned in-memory `DataContractRegistry` preview store built from portable `ReferenceEntity`/`Route` fixtures, switched the remaining route previews away from `Route.sample` / persisted `.database(id:)` setup, and updated `Route.asyncObjectKeys(sortedBy:using:)` to sort alphanumeric lists from the injected `spatialRead` contract instead of falling back to direct Realm reads. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- Routed retained-destination temporary mutation through the async `spatialWrite.setReferenceEntityTemporary(id:temporary:)` contract, updated `DestinationManager`, `ReferenceEntityRuntime`, and the backend runtime integration to use that async path, and removed the now-redundant `ReferenceEntityLookup.setTemporary` package helper so `ReferenceEntityLookup` is read-only again. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- Moved the app-facing tile-ETag lookup from the standalone `OSMTileCacheLookup` helper onto `SpatialDataCacheRuntime.etag(for:)`, updated `OSMServiceModel` to use that runtime entry point, and demoted `OSMTileCacheLookup` itself back to package-internal scope. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- Trimmed `Roundabout`'s exported surface by replacing the public `intersection` storage exposure with a narrower public `location` accessor, then updated the intersection callout flow to use that location-only API. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- Replaced the public `ReferenceEntitySnapshot` transport bag with narrower `ReferenceEntityLookup` accessors (`poi`, `entityKey`, `isTemporary`, `nickname`, and `estimatedAddress` by ID), updated the destination runtime adapter to use those accessors directly, and demoted `ReferenceEntitySnapshot` plus `ReferenceEntityLookup.snapshot(byID:)` back to package-internal scope. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- Replaced the public low-level `GDASpatialDataResultEntity.nameTagLocalizationKey` helper with the narrower semantic `isGenericPOI` predicate, updated auto-callout tracking to use that predicate plus the localized display name instead of the raw localization key, and kept the underlying localization-key computation package-internal. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- Replaced the remaining app/test reach-backs to `SpatialDataCache.referenceEntityByKey` with the narrower `ReferenceEntityLookup` accessors where they only needed destination POI metadata, then demoted `SpatialDataCache.referenceEntityByKey` back to package-internal scope. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- Added public `SpatialDataCacheRuntime` wrappers for nearby reference-entity and generic-location reads, rewired the remaining app-owned callers in `SpatialDataContext` and `SpatialDataRuntimeEntrypoints` to use that runtime surface, and demoted `SpatialDataCache.referenceEntitiesNear` plus `genericLocationsNear` back to package-internal scope. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- Rewired the remaining app-owned POI lookup callers to use `SpatialDataCacheRuntime.poi(by:)` and demoted `SpatialDataCache.searchByKey` back to package-internal scope, leaving direct POI cache resolution public only through the runtime wrapper and contract surfaces. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- Added public `SpatialDataCacheRuntime` wrappers for tile-data reads and reference/destination tile selection, rewired the remaining app-owned `SpatialDataContext` callers to use that runtime surface, and demoted `SpatialDataCache.tileData(for:)` plus `tiles(...)` back to package-internal scope. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.

## Next Steps
1. Continue tightening the remaining `SoundscapeIOSRealm` public/testable surface after the cutover by pushing test-only reachability through `@testable import SoundscapeIOSRealm` where appropriate and demoting symbols that still do not need to be public API; previews no longer require persisted Realm sample bootstrapping, so the remaining public holdouts should now be driven by actual runtime/test call sites rather than preview-only support.
2. Continue shrinking the package-support/helper slice now that `ReferenceEntityLookup` exposes only narrow lookup accessors, `SpatialDataCache.referenceEntityByKey`, `referenceEntitiesNear`, `genericLocationsNear`, `searchByKey`, `tileData(for:)`, `tiles(...)`, and `OSMTileCacheLookup` are package-internal again, `Roundabout` no longer exposes its backing `Intersection`, and `nameTagLocalizationKey` is internalized behind `isGenericPOI`, especially the backend-only conveniences that still live in `RealmPOISupport.swift` and adjacent support files.
3. Expand package-oriented validation around the backend split so the app target continues consuming explicit `SoundscapeIOS` products rather than drifting back to direct Realm-source ownership.

## Handoff
- Use `docs/plans/data_modularization_north_star.md` for the stable target.
- Use this file for current status only.
- Use `docs/plans/artifacts/2026-03-11-realm-readiness-audit.md` for the current file-by-file Realm replaceability inventory; the runtime-decoupling pass, bridge-package adoption, contract-injection cleanup, and route/detail persistence cleanup are complete, and the next slice is the remaining support-slice/package-compatibility work before the first physical backend product.
- Temporary destination creation and retained-destination temporary mutation are now contract-backed, the app-owned tile ETag path now goes through `SpatialDataCacheRuntime` instead of a standalone package helper, nearby reference/generic-location reads, POI lookups, tile-data reads, and reference/destination tile selection now also go through `SpatialDataCacheRuntime`, `Roundabout` now exposes location without exporting its backing `Intersection`, `ReferenceEntityLookup` no longer exports its snapshot transport type, `SpatialDataCache.referenceEntityByKey` is internalized behind narrower lookup helpers, `nameTagLocalizationKey` is internalized behind `isGenericPOI`, and previews now use an app-owned in-memory contract-backed fixture instead of a persisted Realm bootstrap; the next slice is the remaining public support surface plus additional helper trimming in `RealmPOISupport.swift` and adjacent support files.
