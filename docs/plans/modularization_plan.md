<!-- Copyright (c) Soundscape Community Contributers. -->

# Modularization Plan

Last updated: 2026-03-22

## Summary
Keep portable data/domain logic in `apps/common`, keep `DataContractRegistry.spatialData` as the only app-facing storage ingress, and continue narrowing the `SoundscapeIOSRealm` helper/support surface until the remaining Realm backend boundary is boring and explicit.

The plan is no longer to force extraction for its own sake. The current trajectory is:
- keep the shared portable core stable in `apps/common`
- keep app/runtime composition in `apps/ios`
- keep Realm infrastructure isolated and reduce package-support spillover before attempting any further boundary moves

## Scope
In scope:
- Shared domain/value/helper extraction into `apps/common`
- App-facing storage boundary shape and contract usage
- Realm isolation and `SoundscapeIOSRealm` surface cleanup
- Low-noise validation, enforcement scripts, and plan/doc hygiene

Out of scope:
- New abstraction families such as DTO stacks or extra registry layers
- UI or behavior refactors that do not improve the modularization boundary
- Package splits that only reshuffle files without reducing coupling

## Current Status
Current assessment as of 2026-03-20:
- `SSDataStructures`, `SSGeo`, `SSLanguage`, `SSDataDomain`, and `SSDataContracts` are extracted into `apps/common`.
- `SSLanguage` extraction is effectively complete; the remaining work there is maintenance and boundary enforcement, not another broad migration phase.
- `DataContractRegistry.spatialData` is the only app-facing storage entry point. The old split registry surface is no longer the public direction.
- `SoundscapeIOSData` and `SoundscapeIOSRealm` are real local package products consumed by the app/test targets.
- Realm replaceability is structurally much healthier than before: the backend candidate boundary is currently `19` backend-ready files, `3` runtime-owned files, and `7` package-support helpers, with enforcement via `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`.
- The main remaining frontier is not broad architecture. It is support-surface cleanup: shrinking live helper/API exposure in `RealmPOISupport.swift`, `Intersection.swift`, and adjacent support files so the package boundary reflects actual app/runtime needs.

Plan trajectory:
1. Keep trimming package-facing helper surface that the app no longer needs.
2. Move newly portable value/helper logic into `apps/common` when it becomes platform-neutral.
3. Reassess physical backend extraction only when the remaining support slice is small and stable enough that the move reduces complexity instead of hiding it.
4. Keep docs, checkers, and package boundaries aligned in the same change so the plan stays trustworthy.

## Boundary Rules
1. `DataContractRegistry.spatialData` remains the only app-facing storage ingress.
2. Do not reintroduce split registry APIs, sync-store seams, or a second registry layer.
3. `RealmSwift` imports stay confined to `Data/Infrastructure/Realm/**`.
4. Non-infrastructure code should not depend directly on Realm object models or `SpatialDataCache`.
5. Prefer moving runtime-neutral logic into `apps/common`; keep Apple-framework/runtime composition in `apps/ios`.
6. Do not widen `SoundscapeIOSRealm` public API just to avoid a small app-owned wrapper if the wrapper is the cleaner boundary.

## Validation Snapshot
Preferred local workflow:
1. `bash apps/ios/Scripts/ci/run_local_validation.sh -- --output quiet`
2. `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`
3. `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`

Latest recorded modularization-focused results:
- 2026-03-16: `swift build --package-path apps/ios --target SoundscapeIOSRealm` passed.
- 2026-03-16: `swift test --package-path apps/ios -q` passed.
- 2026-03-16: `bash apps/ios/Scripts/ci/check_spatial_data_cache_seam.sh` passed.
- 2026-03-16: `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh` passed.
- 2026-03-16: `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet` passed.

## Progress Updates
- 2026-03-22: Deleted the app-side `CompoundFilterPredicate.swift`, `FilterPredicate.swift`, `POIQueue.swift`, `SortPredicate.swift`, `LastSelectedPredicate.swift`, `DistancePredicate.swift`, `SuperCategoryPredicate.swift`, `TypePredicate.swift`, and `LocationPredicate.swift` alias shells after switching the last app-side callers to import `SSDataDomain` directly, further shrinking the leftover iOS-side compatibility layer to files that still carry real app-owned behavior. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet` (after one simulator-launch retry).
- 2026-03-22: Deleted the app-side `GenericLocation.swift`, `VectorTile.swift`, `CompassDirection.swift`, `Quadrant.swift`, and `Typeable.swift` bridge aliases after confirming the remaining app/test callers already import `SoundscapeIOSData`, `SSDataContracts`, `SSGeo`, or `SSDataDomain` directly, trimming another batch of duplicate iOS-only shims that no longer add boundary value. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-22: Deleted the empty app-side `POI+Similarity.swift` placeholder after confirming the actual POI similarity behavior already lives in `SSDataDomain`, removing one more duplicate iOS-side shim shell left behind from the shared-module cutover. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet` (after one simulator-launch retry).
- 2026-03-22: Deleted the app-side `PrimaryType.swift` and `SecondaryType.swift` bridge aliases after switching the remaining app/test callers to import `SSDataDomain` directly, further reducing duplicate iOS-only type shims that no longer add boundary value beside the shared module. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet` (after one simulator-launch retry).
- 2026-03-22: Deleted the stale app-side `POI.swift`, `POI+Distance.swift`, and empty `POI+Extensions.swift` shim files after confirming the live POI bridge surface already comes from `SoundscapeIOSData`, trimming duplicate iOS-side helpers and placeholder project references that no longer participate in the package-backed path. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet` (after one simulator-launch retry).
- 2026-03-22: Removed the empty trailing `Intersection` helper extension block from `Intersection.swift`, trimming one more dead package-side shell now that the live app-only intersection convenience logic has moved elsewhere. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-22: Deleted the stale app-side `GDASpatialDataResultEntity+Typeable.swift` placeholder after the actual `Typeable` conformance settled fully in `SoundscapeIOSRealm`, trimming one more dead compatibility artifact from the iOS target without changing live behavior. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-22: Trimmed `RealmPOISupport.swift` by dropping unnecessary public visibility from the internal `Address: SelectablePOI` witness surface, keeping that support conformance backend-local instead of exporting witness symbols for a non-public Realm type. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-22: Moved the `Road` bridge protocol out of `SoundscapeIOSRealm` and into `SoundscapeIOSData`, deleting the last Realm support-file declaration for that app-facing POI specialization while leaving backend/runtime callers unchanged apart from explicit bridge imports. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-22: Moved `Intersection.roads` off the exported `SoundscapeIOSRealm` `roadKeys` helper by adding a narrow runtime road lookup for intersection keys, rewiring the app-owned extension through `ReverseGeocoderLookup.roads(for:)`, and keeping the package-side road ID storage internal to the backend. Validation passed with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-22: Moved `Intersection.roads` off the exported `SoundscapeIOSRealm` surface by exposing only `roadKeys` from the package and rebuilding the road lookup in the app-owned `SecondaryRoadsContext` extension, further narrowing the package to primitive intersection data instead of app-facing road convenience. Validation stayed green with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-22: Moved the app-only `Intersection.localizedName` and `Intersection.location` conveniences plus the `Locatable` / `Localizable` conformances off the exported `SoundscapeIOSRealm` surface, deleting the dead package-side naming cache/helper path and keeping those behaviors in app-owned extensions for reverse-geocoder and preview callers. Validation stayed green with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-21: Removed the dead package-side `SecondaryRoadsContext.swift` localization helper from `SoundscapeIOSRealm` after the remaining `localizedSecondaryRoadNames` behavior settled fully onto the app-owned extension, shrinking the backend candidate boundary to `19` backend-ready files, `3` runtime-owned files, and `7` package-support helpers. Validation stayed green with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-21: Removed the now-dead package-side `Road` helper implementation block from `SoundscapeIOSRealm`, leaving only the exported `Road: POI` protocol while the app-owned `SecondaryRoadsContext` extensions continue to own road geometry/roundabout/intersection convenience behavior. Validation stayed green with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-21: Moved `RoadDirection` off the exported `SoundscapeIOSRealm` surface and into the existing app-owned `SecondaryRoadsContext` helper file, leaving the package focused on the `Road` protocol while keeping preview/callout callers on the iOS side. Validation stayed green with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-21: Removed the now-dead package-side `Intersection` road-direction calculation block after roundabout and preview direction logic moved app-owned, trimming more stale helper logic out of `SoundscapeIOSRealm` without changing the live app/runtime path. Validation stayed green with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-21: Moved roundabout synthesis and access back into app-owned helpers by promoting `Code/Data/Models/Helpers/Roundabout.swift` from fallback-only code to the main implementation, shifting the needed road/intersection helpers onto app-owned `SpatialDataCacheRuntime`-backed extensions, and removing `Roundabout.swift` plus `Intersection.roundabout` from the exported `SoundscapeIOSRealm` surface. The backend candidate boundary is now `19` backend-ready files, `3` runtime-owned files, and `8` package-support helpers. Validation stayed green with `swift build --package-path apps/ios --target SoundscapeIOSRealm`, `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-21: Moved the app-facing `Intersection.directions(relativeTo:)` entry point off the exported `SoundscapeIOSRealm` surface and into the app-owned intersection helper extension, leaving the lower-level package road-direction machinery in place for backend-owned roundabout support while preserving callout/generator behavior in `apps/ios`. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-21: Narrowed roundabout membership off the exported `SoundscapeIOSRealm` surface by replacing `Roundabout.contains(_:)` with the key-based `containsIntersection(withKey:)`, then rewired the app-owned current-roundabout tracking path to use the narrower helper while keeping the no-package fallback aligned. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-20: Moved `Intersection.localizedName(excluding:)` off the exported `SoundscapeIOSRealm` surface and into the app-owned intersection/road helper extension, keeping package-owned intersection naming cache behavior intact while leaving reverse-geocoder/UI callers on the iOS side. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-20: Moved `Road.coordinates` and `Road.differsInType(from:)` off the exported `SoundscapeIOSRealm` surface and behind the app-owned `Road` extension/runtime seam, leaving the package-side road geometry helpers internal to the backend while preview/geocoding/intersection callers keep the same app-facing API. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-20: Moved `Road.intersections` off the exported `SoundscapeIOSRealm` surface and into an app-owned `Road` extension backed by a narrow `SpatialDataCacheRuntime.intersections(forRoadKey:)` hook, keeping package-internal road traversal logic intact while leaving preview/geocoding callers on the iOS side. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-20: Moved `ReferenceEntity`’s app-facing convenience surface (`name`, `address`, display helpers, sync POI/distance lookup helpers) out of `SoundscapeIOSRealm` and back into the app-owned `ReferenceEntity.swift` wrapper, leaving only an internal package helper extension plus a narrow cached-address runtime projection for iOS call sites. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-20: Narrowed the generic-POI helper surface by removing package-wide `POI.isGenericPOI`, exposing that semantic only on `GDASpatialDataResultEntity`, and rewiring the remaining auto-callout/test callers through the concrete Realm-backed type that actually owns the behavior. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet` after cleaning up local scratch DerivedData directories.
- 2026-03-20: Moved `Road.intersection(atCoordinate:)` out of `SoundscapeIOSRealm` and into an app-owned `Road` extension, keeping the package surface focused on the broader road/intersection data it still owns while leaving preview/geocoding convenience lookup in `apps/ios`. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-20: Moved cached-address projection off the generic `POI` package surface and onto `ReferenceEntity.cachedAddressRecord`, then rewired the remaining marker/detail/settings callers through `ReferenceEntity` and `LocationDetail` instead of a broad POI-wide helper. Validation stayed green with `swift test --package-path apps/ios -q`, `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh`, and `bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet`.
- 2026-03-20: Reset the active modularization plan and related agent docs around the actual current state: `spatialData` is the app-facing storage boundary, language extraction is maintenance-only, and the near-term work is helper-surface cleanup rather than more historical milestone logging.
- 2026-03-16: Removed the deprecated split `DataContractRegistry` configure/accessor surface and collapsed dispatch coverage onto unified `spatialData`, leaving the support/helper slice as the active cleanup frontier.
- 2026-03-11: Defined and enforced the first physical Realm backend candidate boundary (`19` backend-ready, `3` runtime-owned, `9` support helpers) with `check_realm_backend_candidate.sh`.
- 2026-03-10: Completed the major portable-core extraction wave into `apps/common`, including `SSGeo`, `SSLanguage`, `SSDataDomain`, and `SSDataContracts`, while keeping `DataContractRegistry` as the iOS composition root.

## Next Steps
1. Continue deleting duplicate app-side bridge aliases whose callers already import the shared/package module directly, then reassess the remaining temp-model wrappers file by file so app-owned behavior is preserved where needed.
2. Keep moving clearly app-only `Intersection` / road convenience APIs behind app-owned wrappers/extensions instead of keeping them public in `SoundscapeIOSRealm`.
3. When a helper becomes portable, move it to `apps/common` and update both this plan and `AGENTS.md` in the same change.
4. Reassess the backend candidate boundary only after the helper-support slice is materially smaller; do not force another package move before the surface is ready.

## Handoff
- Use `docs/plans/data_modularization_north_star.md` for stable boundary rules.
- Use `docs/plans/language_modularization_plan.md` for the completed/maintenance-only `SSLanguage` slice.
- Use `docs/plans/artifacts/2026-03-11-realm-readiness-audit.md` for the file-by-file readiness inventory.
- Use `docs/plans/artifacts/2026-03-11-realm-backend-candidate.md` for the current backend candidate composition and checker expectations.
