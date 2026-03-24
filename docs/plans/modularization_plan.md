<!-- Copyright (c) Soundscape Community Contributers. -->

# Modularization Plan

Last updated: 2026-03-24

## Summary
Keep portable data/domain logic in `apps/common`, keep `DataContractRegistry.spatialData` as the only app-facing storage ingress, and continue narrowing the `SoundscapeIOSRealm` helper/support surface until the remaining Realm backend boundary is explicit, low-drift, and cheap to maintain.

The goal is not to force extraction for its own sake. The current direction is:
- keep the shared portable core stable in `apps/common`
- keep app/runtime composition in `apps/ios`
- keep Realm infrastructure isolated and shrink support/public surface before attempting any further backend boundary move

## Scope
In scope:
- Shared domain/value/helper extraction into `apps/common`
- App-facing storage boundary shape and contract usage
- Realm isolation and `SoundscapeIOSRealm` support-surface cleanup
- Low-noise validation, enforcement scripts, and doc/plan hygiene

Out of scope:
- New abstraction families such as DTO stacks or extra registry layers
- UI or behavior refactors that do not improve the modularization boundary
- Package moves that only reshuffle files without reducing coupling or public surface
- Logging every tiny helper deletion in the active plan instead of the git history

## Current Status
Current assessment as of 2026-03-24:
- Assessment: on track.
- `SSDataStructures`, `SSGeo`, `SSLanguage`, `SSDataDomain`, and `SSDataContracts` are extracted into `apps/common`.
- `SSLanguage` is in maintenance mode; it is no longer an active extraction frontier.
- `DataContractRegistry.spatialData` is the only app-facing storage entry point, and the old split registry direction is retired.
- `SoundscapeIOSData` and `SoundscapeIOSRealm` are real local package products consumed by the app/test targets.
- Realm replaceability is materially better than before: the enforced backend candidate boundary is `19` backend-ready files, `3` runtime-owned files, and `6` package-support helpers, verified by `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`.
- The remaining modularization work is support-surface cleanup, not broad architectural surgery. The current hotspot is the reduced set of package-support and app-owned convenience surfaces around `RealmPOISupport.swift`, `Intersection.swift`, and the remaining route/reference lookup helpers that still sit adjacent to the Realm backend boundary.
- The latest support-surface trim keeps the app-facing Realm model surface readable but less mutable: non-test callers still read `GDASpatialDataResultEntity` and `Intersection` state directly, while backend-only raw writes continue moving behind package-internal/testable boundaries.
- The remaining runtime-helper cleanup should prefer canonical domain reads over field-by-field adapter sprawl. Where app-owned code still needs marker metadata from the backend runtime seam, the target shape is a narrow `ReferenceEntity` read plus app-owned composition through generic seams like `poi(by:)`, not another ad hoc transport bag or dedicated reference-only helper family.
- Launch/bootstrap helpers are part of the same support-surface story. If a cache/runtime bootstrap hook is only needed during backend installation, prefer moving that call under `RealmBackend.install(...)` and leaving the raw runtime hook internal/testable instead of exposing another direct app-launch entry point.
- App-owned files should import `SoundscapeIOSRealm` only when they directly consume backend/runtime-hook symbols. Stale package imports in UI, behavior, haptics, and preview code are coupling noise and should be removed once those files depend only on app-owned or shared-domain surfaces.
- The active plan is now focused on boundary value. Tiny local helper removals only matter when they reduce package exposure, app-owned wrapper sprawl, or cross-boundary coupling.

Plan trajectory:
1. Keep the portable core stable and move only clearly platform-neutral logic into `apps/common`.
2. Keep app/runtime composition in `apps/ios`, with `DataContractRegistry` as the single storage composition root.
3. Narrow the remaining Realm support/public surface before reconsidering any larger backend extraction step.
4. Keep docs, checkers, and package boundaries aligned in the same change so the plan remains trustworthy.

## Boundary Rules
1. `DataContractRegistry.spatialData` remains the only app-facing storage ingress.
2. Do not reintroduce split registry APIs, sync-store seams, or a second registry layer.
3. `RealmSwift` imports stay confined to `Data/Infrastructure/Realm/**`.
4. Non-infrastructure code should not depend directly on Realm object models or `SpatialDataCache`.
5. Prefer moving runtime-neutral logic into `apps/common`; keep Apple-framework/runtime composition in `apps/ios`.
6. Do not widen `SoundscapeIOSRealm` public API just to avoid a small app-owned wrapper if the wrapper is the cleaner boundary.
7. Use the active plan for current steering and `docs/plans/artifacts/**` for deep history or file-by-file inventories.

## Validation Snapshot
Preferred local workflow:
1. `bash apps/ios/Scripts/ci/run_local_validation.sh -- --output quiet`
2. `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`
3. `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`

Latest modularization-focused review evidence:
- 2026-03-24: `swift build --package-path apps/ios --target SoundscapeIOSRealm`
- 2026-03-24: `swift test --package-path apps/ios -q`
- 2026-03-24: `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`
- 2026-03-24: `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`
- 2026-03-23: `bash apps/common/Scripts/check_forbidden_imports.sh`
- 2026-03-23: `swift build --package-path apps/ios --target SoundscapeIOSRealm`
- 2026-03-23: `swift test --package-path apps/common -q`
- 2026-03-23: `swift test --package-path apps/ios -q`
- 2026-03-23: `bash apps/ios/Scripts/ci/check_spatial_data_cache_seam.sh`
- 2026-03-23: `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`
- 2026-03-23: `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`

## Progress Updates
- 2026-03-24: Centralized the remaining app-owned `SpatialDataCacheRuntime` lookups used by non-infrastructure code into the existing app-owned `ReferenceEntity.swift` hub, alongside the Realm model aliases. `OSMServiceModel`, `ReverseGeocoderResultTypes`, `SpatialDataView`, `SecondaryRoadsContext`, `RoadAdjacentDataView`, and `DestinationManager` now call that app-owned runtime shim instead of importing `SoundscapeIOSRealm` directly. The remaining direct app-target package imports are now down to the startup/install runtime files plus the central alias/runtime hub and the approved debug fallback shim. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-24: Centralized the remaining app-owned backend model name aliases in `ReferenceEntity.swift` (`Intersection` and `GDASpatialDataResultEntity`) and removed another batch of direct `SoundscapeIOSRealm` imports from intersection/preview/geocoder files that only needed those model names, including `IntersectionCallout`, `IntersectionGenerator`, `IntersectionDecisionPoint`, `IntersectionFinder`, `IntersectionSearchResult`, `Roundabout`, `AlongRoadLocationCallout`, `ReverseGeocoderContext`, `SpatialDataViewProtocol`, and the app-owned `GDASpatialDataResultEntity: Path` extension. The remaining direct app-target package imports are now concentrated in files that still use real backend runtime hooks such as `SpatialDataCacheRuntime`, startup/install entrypoints, destination storage helpers, or the central alias hub itself. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-24: Removed another batch of stale `SoundscapeIOSRealm` imports from behavior-layer files that already depend only on app-owned behavior/runtime types plus `SoundscapeIOSData`, including `OnboardingBehavior`, `Wand`, `PreviewBehavior`, and `RouteGuidanceGenerator`. This keeps the remaining behavior-layer package imports concentrated in files that still name backend types such as `Intersection`, `ReferenceEntity`, or other Realm-backed seams directly. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-24: Removed a route-focused batch of stale `SoundscapeIOSRealm` imports from app-owned route presentation and import flows, including `RouteDetail`, `RouteLoader`, `RouteStore`, `RouteEditView`, `RouteDetailsView`, and `RouteParametersHandler`. Those files now depend on app-owned/shared `Route` helpers and `DataContractRegistry` contracts without carrying a direct Realm package import, which makes the remaining route-area package imports a better signal of real backend coupling. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-24: Removed another stale-import batch from the app-owned location-detail and POI-table layer, including `LocationCallout`, `EstimatedLocationDetail`, `LocationDetail`, `MarkerTableViewCellConfigurator`, and `POITableViewCellConfigurator`. Those files now rely on shared `ReferenceEntity` / `POI` aliases and app-owned loaders/runtime seams without a direct `SoundscapeIOSRealm` import, further concentrating the remaining package imports around files that still name backend types like `Intersection` or `SpatialDataCacheRuntime`. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-24: Removed the last stale `SoundscapeIOSRealm` import from the default exploration path by trimming `ExplorationGenerator`, which now uses only app-owned data views plus the shared `ReferenceEntity` alias. The remaining default-behavior package imports are now concentrated in files that still explicitly name backend symbols such as `Intersection`, `GDASpatialDataResultEntity`, or runtime cache helpers. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-24: Moved generic-POI tracking semantics (`POI.isGenericOSMPOI` / `keyForTracking`) out of `AutoCalloutGenerator` and into the app-owned POI/reference helper layer, which removed the last behavior-side `SoundscapeIOSRealm` import from `AutoCalloutGenerator` without changing callout deduplication behavior. The remaining default-behavior package imports now sit only on the intersection-specific files that still name backend `Intersection` state directly. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-24: Removed a batch of stale `SoundscapeIOSRealm` imports from app-owned UI, haptics, nearby, and preview files that no longer reference package symbols after the recent support-surface cleanup. This keeps the app target's explicit package dependency in place while making the remaining direct `SoundscapeIOSRealm` imports a more accurate signal of real backend/runtime-hook coupling. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-24: Moved default spatial search/geocoder bootstrap under `RealmBackend.install(...)` and removed the direct app-launch dependency on `SpatialDataCacheRuntime.configureDefaults()`. `DynamicLaunchViewController` no longer calls the cache runtime directly, and the bootstrap helper now stays internal/testable-only while runtime installation preserves the existing non-test behavior. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-24: Removed the dedicated reference-entity POI/address runtime helpers after shifting app-owned `ReferenceEntity` conveniences onto the canonical domain read plus generic POI lookup. `SpatialDataCacheRuntime.referenceEntityPOI(byID:)` and `referenceEntityCachedAddressRecord(byID:)` are gone, `SpatialDataDestinationEntityStore` now materializes destination POIs from `referenceEntity(byID:)?.getPOI()`, and the app-owned `ReferenceEntity` wrapper resolves address/distance/display behavior from `entityKey` through `SpatialDataCacheRuntime.poi(by:)` with the existing generic-location fallback. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-24: Collapsed the field-by-field reference-entity runtime metadata surface onto the canonical domain `ReferenceEntity` read. `SpatialDataCacheRuntime` now exports `referenceEntity(byID:) -> ReferenceEntity?` again for destination metadata, the dedicated `referenceEntityKey` / `referenceEntityIsTemporary` / `referenceEntityNickname` / `referenceEntityEstimatedAddress` runtime helpers are gone, and `SpatialDataDestinationEntityStore` now reads those values from the returned domain model while keeping the existing POI/address-specific helpers for app-owned convenience flows. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-24: Narrowed the public mutability of backend-owned Realm models without changing the readable app-facing surface. `GDASpatialDataResultEntity.key`, `name`, `superCategory`, and `addressLine`, plus `Intersection.key`, are now writable only inside `SoundscapeIOSRealm` or `@testable` coverage, which removes another small set of legacy public setters that app/runtime callers were no longer using directly. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-24: Moved the specialized iOS storage contract family (`SpatialReadContract`, `SpatialWriteContract`, `SpatialMaintenanceWriteContract`, `SpatialDataContract`) out of the Realm package-support layer and into `apps/ios/Sources/SoundscapeIOSData/StorageContracts.swift`. `SoundscapeIOSRealm` now depends on those bridge-layer contracts instead of exporting them itself, `RealmContracts.swift` is gone, and the backend-side helper slice keeps only the small internal `SortStyle.swift` shim plus the existing route/POI support files. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-24: Moved the shared iOS-only `Route.firstWaypointLocation` and `Route.init(name:description:waypoints:firstWaypointCoordinate:)` bridge helpers out of `SoundscapeIOSRealm` support code and into `apps/ios/Sources/SoundscapeIOSData/Route.swift`. This removed duplicate copies from both `RealmContractSupport.swift` and the app-side temp-route wrapper while keeping the Realm package focused on storage-specific helpers instead of generic route/CoreLocation bridging. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-23: Moved the portable POI-to-`MarkerParameters` payload assembly into `apps/common/Sources/SSDataContracts/MarkerParameters+POISerialization.swift`, deleting the duplicated `EntityParameterRepresentablePOI` / `MarkerParameters.init(entity:...)` support from both app serialization and Realm package-support code. The iOS app and Realm backend now keep only the runtime-backed `ReferenceEntity` / contract lookup wrappers that actually depend on local storage behavior. Validation passed with `swift test --package-path apps/common -q`, `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-23: Removed redundant route-import temp-model scaffolding by deleting the dead `RouteWaypoint.init(index:markerId:importedLocationDetail:)` convenience and inlining the single-use `RouteParametersHandler.makeRouteWaypoint(...)` flow into `makeRoute(from:)`. The import path now owns its small async waypoint assembly directly instead of bouncing through extra helpers. Validation passed with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-23: Rewrote `AGENTS.md` and this plan to match the current repo state, keep the active plan decision-oriented, and push deep historical detail back into `docs/plans/artifacts/**` instead of continuing the micro-changelog pattern.
- 2026-03-22: Completed a broad cleanup pass that removed stale app-side alias shells and forwarding wrappers, confirmed the app/test targets consume `SoundscapeIOSData` and `SoundscapeIOSRealm` directly, and reduced the Realm package-support slice to the current `6` helper files.
- 2026-03-21 to 2026-03-22: Moved app-facing `Intersection` / road convenience behavior back onto app-owned wrappers/extensions, keeping the backend package focused on primitive backend data instead of UI/runtime conveniences.
- 2026-03-20: Reset the modularization direction around the real current state: `spatialData` is the storage boundary, `SSLanguage` is maintenance-only, and the immediate work is support-surface cleanup rather than more extraction milestones.
- 2026-03-10 to 2026-03-16: Landed the major portable-core extraction wave into `apps/common` and removed the deprecated split `DataContractRegistry` direction, establishing the current shared-core plus single-ingress foundation.

## Next Steps
1. Continue auditing the remaining public/package-facing declarations around `RealmPOISupport.swift`, `Intersection.swift`, `SpatialDataCacheRuntime`, and adjacent backend models, prioritizing legacy helper methods that can collapse onto canonical domain reads plus generic seams, or move to install-owned/bootstrap-owned flows and package-internal / `@testable` reachability without widening backend internals. As part of that sweep, keep trimming app-owned `SoundscapeIOSRealm` imports that no longer correspond to real package symbol use.
2. Keep app-owned convenience APIs for roads, intersections, previews, and route/reference presentation logic on the iOS side unless they become genuinely portable.
3. Move newly portable helper/value logic into `apps/common` only when it is clearly platform-neutral and reduces coupling rather than creating another compatibility layer.
4. After each modularization change, update this plan and `AGENTS.md` in the same change and re-run the modularization-focused checks above.

## Handoff
- Use `docs/plans/data_modularization_north_star.md` for stable boundary rules.
- Use `docs/plans/language_modularization_plan.md` for the maintenance-only `SSLanguage` slice.
- Use `docs/plans/artifacts/2026-03-11-realm-readiness-audit.md` for the file-by-file readiness inventory.
- Use `docs/plans/artifacts/2026-03-11-realm-backend-candidate.md` for the backend candidate composition and checker expectations.
