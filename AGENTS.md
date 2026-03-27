<!-- Copyright (c) Soundscape Community Contributers. -->

# Soundscape Agent Instructions

This file is the canonical instruction source for coding agents in this repository.

## Repository Map
- `apps/ios/`: iOS app (`GuideDogs.xcworkspace`, app code, unit tests, CI scripts).
- `apps/common/`: shared Swift package for platform-agnostic modules (currently `SSDataStructures`, `SSGeo`, `SSLanguage`, `SSDataDomain`, `SSDataContracts`).
- `svcs/data/`: open-source data-plane ingestion/tile tooling (Python, Docker, SQL, Helm chart assets).
- `docs/`: project documentation.
- `.github/workflows/`: CI definitions (use these as command truth for automation-aligned docs).

## iOS Architecture Snapshot
- Behavior framework lives under `apps/ios/GuideDogs/Code/Behaviors`.
- `BehaviorBase` manages manual/automatic generators plus typed event streams (`allEvents`, `userInitiatedEvents`, `stateChangedEvents`).
- `EventProcessor` is the central router and processes events through an async event queue/loop (ordered handling on `@MainActor`).
- `CalloutCoordinator` owns callout queueing, interruption, hush behavior, and playback sequencing.
- `AudioPlaybackActor` provides async audio playback control for the coordinator and wraps `AudioEngine` interactions.
- `HandledEventAction` is the behavior-to-processor contract for callout playback, event fan-out, and interrupt requests.
- `SSDataStructures` now lives in `apps/common` and is imported by iOS targets that need queue/stack/token/thread-safe primitives.
- `SSGeo` now lives in `apps/common` and provides portable location payloads, heading/quadrant/path helpers, centroid calculations, Web-Mercator projection helpers, and basic geodesic math without `CoreLocation`.
- `SSLanguage` now lives in `apps/common` and provides portable localization helpers, distance/direction/intersection/street-address/cardinal-movement/location-summary formatters, locale helpers, and package-owned shared language resources.
- Localization validation now checks both `apps/ios/GuideDogs/Assets/Localization` and `apps/common/Sources/SSLanguage/Resources`, and it blocks reintroducing `SSLanguage`-owned helper keys into the iOS app bundle.
- `SSDataDomain` now lives in `apps/common` and hosts canonical route/reference domain value models plus shared POI/category/type/filter/sort/queue/query abstractions and portable POI matching logic shared with iOS.
- `SecondaryRoadsContext` now lives in `apps/common/Sources/SSDataDomain`; iOS retains only the localized-name extension and runtime-selected context wiring.
- `SSDataContracts` now lives in `apps/common` and hosts shared contract-side value types for storage/read-write boundaries, including universal-link parameter/parsing types, `VectorTile`, the Swift `GDAJSONObject` helper, the raw GeoJSON geometry parser/types after decoupling them from iOS runtime behavior, and the portable POI-to-`MarkerParameters` serialization helper used by both app/runtime and Realm-backed code.

## Data Modularization Status
- `SSDataStructures`, `SSGeo`, `SSLanguage`, `SSDataDomain`, and `SSDataContracts` are extracted into `apps/common`.
- The active migration target is the GRDB-backed shared-storage plan in `docs/plans/modularization_plan.md`, not the previous “Realm behind `DataContractRegistry.spatialData`” end state.
- Current production code still uses `DataContractRegistry.spatialData` and temporary Realm-backed code under `apps/ios/GuideDogs/Code/Data/Infrastructure/Realm`, but treat that as removal debt rather than an architecture to preserve. Realm’s intended steady-state role during rollout is only the one-time user-data migration/import path until that code can be deleted after upgrades have rolled through.
- Current UI state is already app-owned rather than Realm-observed. Marker/route/detail flows should continue to use app-owned stores/loaders as the default UI observation boundary during migration.
- Current replaceability focus: do not add new non-infrastructure production dependencies on Realm object models, `SpatialDataCacheRuntime`, or app-owned Realm alias shims while the GRDB migration is underway.
- `SpatialDataCache` usage is confined to Realm infrastructure and the retired sync-store seam (`SpatialDataStoreRegistry`, `DefaultSpatialDataStore`, `SpatialDataStore`) must not be reintroduced.
- Marker cloud write/update paths are value-shaped (`MarkerParameters` updates, marker-ID deletes) rather than entity-shaped compatibility helpers.
- Shared POI-to-`MarkerParameters` payload assembly lives in `apps/common/Sources/SSDataContracts/MarkerParameters+POISerialization.swift`; keep only runtime-backed marker lookup wrappers and `ReferenceEntity` convenience shims in `apps/ios`.
- `apps/ios/Package.swift` is the real local `SoundscapeIOS` package. It exposes `SoundscapeIOSData` for iOS bridge/shim types and `SoundscapeIOSRealm` for the audited Realm-removal slice; the app target and `UnitTests` consume both products explicitly while that removal work remains in flight.
- The specialized iOS storage contract family (`SpatialReadContract`, `SpatialWriteContract`, `SpatialMaintenanceWriteContract`, `SpatialDataContract`) now lives in `apps/ios/Sources/SoundscapeIOSData`; keep `SoundscapeIOSRealm` focused on temporary migration/removal implementations of those contracts rather than owning the app-facing protocol definitions.
- The app-wide `Path` protocol and POI tracking-key semantics now live in `apps/ios/Sources/SoundscapeIOSData`; keep backend-specific `GDASpatialDataResultEntity` conformances in `SoundscapeIOSRealm` instead of reintroducing app-owned extension files just to recover those behaviors.
- The app-facing `Road` protocol in `apps/ios/Sources/SoundscapeIOSData` now also owns intrinsic road metadata/geometry (`roadType`, roundabout flag, and coordinates); keep backend-specific conformances in `SoundscapeIOSRealm` instead of reintroducing app-owned graph lookups for those fields.
- The app-facing `Intersection` read model now lives in `apps/ios/Sources/SoundscapeIOSData`; keep any remaining Realm-backed intersection storage/mapping contained in `SoundscapeIOSRealm` and the cache/runtime adapter rather than importing `SoundscapeIOSRealm.Intersection` into app feature code again.
- The iOS-specialized storage contract family in `SoundscapeIOSData` now also covers graph reads (`road`, road metadata/geometry, intersections, per-intersection roads, tile snapshots); prefer that contract surface or `ContractBackedSpatialGraphReadService` over new app-owned `SpatialDataCacheRuntime` reach-backs.
- `StorageServiceRegistry` should expose the protocol-shaped storage seams (`RouteStorageService`, `ReferenceStorageService`, `PointOfInterestStorageService`, `SpatialGraphReadService`, `SpatialGraphStorageService`, `SpatialCacheMaintenanceService`) to app-owned callers rather than concrete `ContractBacked...` implementation types.
- The package-owned spatial graph/cache service surface (`SpatialGraphStorageService`, `SpatialGraphReadService`, `SpatialCacheMaintenanceService`, `SpatialDataTileSnapshot`) now lives in `apps/ios/Sources/SoundscapeIOSData`; `SpatialDataTileSnapshot` carries `VectorTile` identity so runtime-owned caches such as `SpatialDataContext` can build sync views without direct sync graph queries. `StorageServiceRegistry.spatialGraphRead` is the preferred async graph entrypoint, route/reference defaults now require the direct GRDB user-data store, the old centralized sync graph compatibility seam is gone, and the old Realm route/reference storage services have been removed from the backend candidate inventory. `spatialCache` currently routes through a GRDB-backed maintenance bridge whose mirrored payloads back tile-snapshot reads plus sync POI/road/intersection compatibility lookups, but that mirror is removal debt, not a destination architecture. Nearby marker / generic-location queries on the async graph surface should prefer the direct GRDB user-data store when bootstrap has already prepared it. App-owned `ReferenceEntity` and road/intersection convenience helpers should resolve through registry helpers that consult loaded `SpatialDataContext` snapshots before that deprecated sync fallback, and the lower `SpatialDataCache` / `SpatialDataCacheRuntime` tile-derived resolvers, OSM cache-search helpers, cached-address backup/search reads, cached-POI selection/recents metadata, low-level tile metadata reads, the old `TileData` compatibility API, and the old unmanaged `Intersection` compatibility helpers should only shrink toward deletion rather than growing new Realm-only object queries or another app-local cache wrapper type.
- Production estimated-address reads now route through `GRDBEstimatedAddressService`, which stores and reuses direct GRDB cache rows instead of reaching the old `SpatialDataCache` reverse-geocoder fallback. The old contract-backed estimated-address/materialization ingress has been removed; keep new POI utility reads on `StorageServiceRegistry.pointsOfInterest`.
- Cached-address lookup plus backup/restore now use the direct GRDB cache tables; do not add new Realm cached-address backfills or writes back into reset, restore, or lookup flows.
- Direct app-owned `DataContractRegistry.spatialData` usage should stay confined to `StorageServiceRegistry` while the migration is in flight. Do not add new feature-level reach-backs to that contract registry from app code, and when transitional contract-backed ingress still has to read user-owned references or generic locations, prefer the direct GRDB user-data store over reviving a separate Realm query helper.
- `SpatialDataProtocol` / `SpatialDataContext` now provide async `getDataViewAsync(...)` helpers for app-owned callers that can absorb async reads without a full sync API break; prefer those helpers over extending new synchronous graph-read usage when working in existing `@MainActor` async flows such as preview/recommender refresh tasks.
- Preview graph protocols now also expose async rebuild/navigation hooks (`RootedPreviewGraph.refreshedAsync()`, `AdjacentDataView.decisionPointForEndpointAsync()`), and preview start/navigation plus preview-road marker enrichment should prefer `StorageServiceRegistry.spatialGraphRead` plus async `ReferenceEntity` POI resolution instead of adding new sync graph reads.
- The contract-backed `MarkerParameters(markerId:using:)` and `RouteParameters(route:context:using:)` helper surface now lives in `apps/ios/Sources/SoundscapeIOSData`; keep backend-only `ReferenceEntity`-to-parameter shims local to the Realm backend instead of reintroducing another generic Realm support file.
- Remaining app-facing Realm model aliases and central runtime shims are migration debt, not preferred patterns. Remove them instead of extending them whenever a GRDB-compatible replacement is available.
- App-owned files should import `SoundscapeIOSRealm` only when they still directly use unavoidable backend/runtime-hook symbols during the transition. Remove stale imports aggressively.
- The current backend candidate boundary is enforced as `25` backend-ready backend-infrastructure files, `3` runtime-owned files (`SpatialDataContext.swift`, `DataContractRegistry+RealmDefaults.swift`, `Samplable.swift`), and `5` package-support helpers. Use `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh` as the source of truth for that split.
- Tile-entity list access still hangs off public `TileData` read-only accessors during the transition, but `TileData` itself is not a long-term app-facing target surface.
- When app-owned formatting or marker/detail logic only needs address semantics from a `POI`, prefer the narrow public `POI.isAddress` semantic over exporting or depending on package-side address snapshot helpers.
- When app-owned cache-reset or backup flows need cached-address payloads, prefer `StorageServiceRegistry.references.cachedAddressRecords()` instead of rebuilding those records from `ReferenceEntity` helper state in UI code.
- Keep cached-address snapshot assembly infrastructure-local inside the backend read-contract adapter (`GRDBSpatialReadContract.cachedAddressRecords()` in the current transition state); do not add reusable Realm-model helper properties just to project the same backup/reset payload shape elsewhere.
- The remaining near-term work is the GRDB migration described in `docs/plans/modularization_plan.md`: consolidate shared storage APIs, remove app-facing backend types, and contain Realm to the one-time user-data migration/removal path rather than further polishing the old boundary.
- The remaining iOS-only geometry/search support files needed by the backend candidate live under `apps/ios/GuideDogs/Code/Data/Infrastructure/Realm/Support`, with backend-side locale/logging/network access routed through `RealmBackendSupportRuntime`.
- Deep candidate inventories and historical rationale live in `docs/plans/artifacts/2026-03-11-realm-readiness-audit.md` and `docs/plans/artifacts/2026-03-11-realm-backend-candidate.md`; keep this file focused on current rules and execution defaults.
- Boundary rule: keep `apps/common` platform-agnostic. Do not import Apple UI/platform frameworks in `apps/common/Sources`.
- Boundary enforcement script: `bash apps/common/Scripts/check_forbidden_imports.sh`.
- Backend candidate enforcement script: `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh` (also verifies the `Soundscape` app target keeps explicit `SoundscapeIOSData` / `SoundscapeIOSRealm` package-product dependencies and framework links, that package-owned Realm files do not drift back into the app target's direct source build phase, and that app-owned `SoundscapeIOSRealm` fallback shims stay limited to the audited compatibility-file list).
- Package tests for extracted modules: `swift test --package-path apps/common -q` (redirect to a log unless diagnosing a failure).
- Package tests for iOS bridge modules: `swift test --package-path apps/ios -q` (redirect to a log unless diagnosing a failure).
- Package build for the remaining Realm-removal product slice: `swift build --package-path apps/ios --target SoundscapeIOSRealm`.

## Common Module Naming
- Use `SS` + concise domain noun for modules in `apps/common` (for example: `SSDataStructures`, `SSUniversalLinks`).
- Avoid `Soundscape*` prefixes and avoid generic names like `Core` or `Common` alone.
- Keep names short, domain-specific, and consistent with import usage in iOS targets.

## Plan Documents
- Active plans live in `docs/plans/`.
- Data modularization and GRDB migration architecture, status, execution order, validation expectations, and end-state rules all live in `docs/plans/modularization_plan.md`.
- `SSLanguage` extraction status and maintenance guidance live in `docs/plans/language_modularization_plan.md`.
- Each active plan must include: summary, scope, current status, progress updates, and next steps.
- After each implementation in plan scope, update the plan document in the same change with current progress and immediate next steps.
- After each completed plan slice, make a commit before starting the next slice. A slice may be intentionally in progress and uncommitted while work is ongoing, but do not carry multiple completed slices in the worktree.
- Keep active plans current-state and decision-oriented; do not let them turn into append-only journals when the git history or plan artifacts already hold that detail.
- Put deep history and file-by-file readiness detail in `docs/plans/artifacts/**` rather than expanding this file or the active plan into a changelog.
- When a plan gets noisy or contradictory, rewrite it around the current trajectory instead of stacking another historical layer on top.
- Prefer commits at stable checkpoints within a slice, and require a commit when a plan slice is complete. Use git history as recovery/safety infrastructure, and keep the active plan explicit about any intentional in-progress breakage before that slice-level commit.
- When modularization lands a new module, update both `docs/plans/modularization_plan.md` and this file's modularization status section (concisely).

## Execution Cadence
- Prefer meaningful scoped batches over one-helper-at-a-time churn. A good modularization step should usually remove or tighten an entire small boundary slice, not just a single trivial helper.
- Prefer larger, coherent migration slices when that reduces churn, even if the app is temporarily non-working between intermediate checkpoints.
- Batch closely related edits when they share the same validation surface, for example:
  - several app-side alias/forwarding shells in the same area
  - a complete package-support visibility cleanup across one Realm support file
  - a full road/intersection convenience move from package-owned code back to app-owned wrappers
- Do not split work into micro-steps solely to create extra plan updates or repeated green runs.
- Keep the batch cohesive and reviewable: avoid mixing unrelated UI, services, and modularization changes just to make a step look larger.
- Progress updates in active plans should describe the completed scoped slice, not enumerate every tiny helper deletion inside that slice.
- Validation should scale to change scope:
  - for docs-only changes, do not run code validation just to be ceremonial
  - for focused modularization batches, prefer the targeted package/seam checks first
  - do not require the full app or full test suite to be green between every intermediate slice when a larger migration batch is still in flight
  - restore a working state and run the appropriate broader validation at stable checkpoints, before handoff, or when a boundary change is ready for review/merge
- When multiple small cleanups obviously belong to the same boundary story, finish the whole slice first, then validate, document, and commit once before moving on.

## Build, Test, and Lint Commands
Use commands aligned with `.github/workflows/ios-tests.yml`, but for local runs always use a simulator that is already installed on the current machine.

Local session rule:
- At the start of each session, check available simulators with `bash apps/ios/Scripts/ci/run_local_ios_build_test.sh --list-simulators` (or `xcrun simctl list devices available`).
- Do not download simulator runtimes just to run local build/tests.
- CI remains pinned in workflow config; do not edit workflow destinations for this.

From repo root:

```bash
# Full common local baseline (default xcodebuild output mode: errors-only):
bash apps/ios/Scripts/ci/run_local_validation.sh

# Localization-only validation (checks iOS assets + SSLanguage resources/boundary):
(cd apps/ios && swift Scripts/LocalizationLinter/main.swift)

# Optional output modes for build/test stage:
bash apps/ios/Scripts/ci/run_local_validation.sh -- --output quiet
bash apps/ios/Scripts/ci/run_local_validation.sh -- --output summary
bash apps/ios/Scripts/ci/run_local_validation.sh -- --output xcpretty
bash apps/ios/Scripts/ci/run_local_validation.sh -- --output raw

# Build/test only (without running other baseline checks):
bash apps/ios/Scripts/ci/run_local_ios_build_test.sh

# Targeted data-modularization suites (low-noise wrapper):
bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh
bash apps/ios/Scripts/ci/run_data_modularization_targeted_tests.sh --output quiet
# Uses the stable default DerivedData path `/tmp/soundscape-modularization-dd`; pass `--derived-data-path` only when a different path is specifically needed.

# Focused seam/boundary spot check (`SpatialDataCache`, direct `RealmHelper` reach-backs, direct `RealmSwift` imports, retired sync-store seam):
bash apps/ios/Scripts/ci/check_spatial_data_cache_seam.sh

# Realm backend candidate classification/boundary spot check:
bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh

# First physical Realm package target (currently Swift 5 mode with warning-only concurrency diagnostics):
swift build --package-path apps/ios --target SoundscapeIOSRealm
```

`check_realm_backend_candidate.sh` also verifies the backend-owned runtime-hook declarations in `RealmBackendHooks.swift`, with hook usage isolated to `RealmBackend.swift`, `GRDBRouteStorageService.swift`, `Route+Realm.swift`, `GRDBReferenceStorageService.swift`, and `RealmReferenceEntity.swift`, plus the Xcode project-side package cutover (`Soundscape` explicitly depends on/links `SoundscapeIOSData` and `SoundscapeIOSRealm`, package-owned Realm files stay out of the app target's direct sources list, and app-owned `#if !canImport(SoundscapeIOSRealm)` compatibility wrappers stay confined to the audited file list). Treat that checker boundary as a containment/removal boundary, not as the desired long-term backend shape: Realm code should only shrink toward a one-time migration/import path and eventual deletion.

`run_data_modularization_targeted_tests.sh` now uses the stable default DerivedData path `/tmp/soundscape-modularization-dd` unless `--derived-data-path` is passed, and both `run_local_ios_build_test.sh` and `run_data_modularization_targeted_tests.sh` auto-clear an entire custom DerivedData path when its `SourcePackages/checkouts` entries exist but their root `Package.swift` manifests are missing. Prefer the shared default path for routine local runs so stale temporary DerivedData folders do not accumulate.

## Tool Output and Context Hygiene
- Watch for high-volume tools (especially `xcodebuild`) polluting agent/user context with low-signal logs.
- Treat context tokens as a limited budget: default to low-noise output and avoid full log streaming unless actively diagnosing a failure.
- Prefer concise output modes and wrappers for repeated actions:
  - `--output quiet` (alias for `summary`) for routine local runs where context minimization is the priority.
  - `--output summary` for the lowest-noise local loop (step pass/fail + counts + log paths).
  - `--output errors` for routine local build/test loops.
  - `--output xcpretty` only when human-readable per-test output is specifically needed (`xcpretty` is available locally).
- For raw SwiftPM package tests, prefer `swift test -q` and redirect stdout/stderr to a log file unless the command fails or detailed output is actively needed for diagnosis.
- When a command is repeated often, prefer a small script in `apps/ios/Scripts/ci/` rather than re-issuing long raw commands.
- When creating or changing a script in `apps/ios/Scripts/ci/`, update this `AGENTS.md` in the same change with command examples, defaults, and supported output/options so future sessions can discover and use it correctly.
- Default to reporting key outcomes + log file locations instead of streaming full command output into the conversation.
- Use raw output only when diagnosing a failure that requires full trace context.

## Dependency Analysis Tooling
- Source-level dependency analysis is available via `tools/SSIndexAnalyzer` (SwiftPM executable using `swiftlang/indexstore-db`).
- Build `SSIndexAnalyzer` locally:

```bash
swift build --package-path tools/SSIndexAnalyzer
```

- Export a timestamped report for later chats/review (writes to `docs/plans/artifacts/dependency-analysis/` and refreshes `latest.txt`):

```bash
bash tools/SSIndexAnalyzer/Scripts/export_analysis_report.sh
```

- Run against latest `GuideDogs` DerivedData index store (auto-discovery defaults):

```bash
swift run --package-path tools/SSIndexAnalyzer SSIndexAnalyzer --top 40 --min-count 2 --file-top 40 --external-top 25
```

- Deterministic index freshness workflow (recommended before exporting a report):

```bash
bash apps/ios/Scripts/ci/run_local_ios_build_test.sh \
  --build-only \
  --derived-data-path /tmp/ss-index-derived \
  --output errors

bash tools/SSIndexAnalyzer/Scripts/export_analysis_report.sh \
  --store-path /tmp/ss-index-derived/Index.noindex/DataStore \
  --top 40 --min-count 2 --file-top 40 --external-top 25
```

- Override analyzer output scope by passing args through the export script:

```bash
bash tools/SSIndexAnalyzer/Scripts/export_analysis_report.sh --top 50 --min-count 3 --file-top 50 --external-top 30
```

- Typical explicit usage (if auto-discovery is not desired):

```bash
swift run --package-path tools/SSIndexAnalyzer SSIndexAnalyzer \
  --store-path /Users/<user>/Library/Developer/Xcode/DerivedData/GuideDogs-<id>/Index.noindex/DataStore \
  --db-path /tmp/ss-index-analyzer-db \
  --source-root apps/ios/GuideDogs/Code \
  --lib-indexstore /Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/lib/libIndexStore.dylib \
  --file-top 30 \
  --external-top 30
```

## Documentation Navigation
Operational/current docs:
- `docs/README.md` (index)
- `docs/Client.md`
- `docs/Services.md`
- `docs/ios-client/onboarding.md`
- `docs/ios-client/overview.md`

Historical planning logs:
- `docs/callout_architecture_plan.md`
- `docs/concurrency_migration_plan.md`

Historical planning docs are valuable context, but commands and tooling details may drift over time. For current execution defaults, use this file and CI workflows.

## Agent Hygiene
- Keep changes scoped and cohesive.
- Prefer updating docs when architecture or workflows change.
- Keep iOS app changes and services changes isolated unless intentionally cross-cutting.
- Use `GDLog*` logging conventions instead of ad-hoc prints when touching runtime logging paths.
- Do not alter Microsoft copyright notices in existing files.
- **NEVER** add Microsoft copyright notices to any files.
- **do** add copyright notice for "Soundscape Community Contributers" to modified or new files

## Domain Model and Abstraction Policy
- Prefer canonical domain models over DTO proliferation. Do not introduce DTO families when existing readable domain/value types can be used directly.
- Keep app-facing names stable and readable. Preserve existing API names/shapes for client code unless a change is strictly necessary for modularization or async correctness.
- For route modularization, the exposed model should remain `Route` and be a value type (`struct`). Realm object types must stay infrastructure-local under `Data/Infrastructure/Realm` and use explicit Realm-prefixed names (for example `RealmRoute`).
- Use async APIs where appropriate, but migrate incrementally with minimal client churn and explicit deprecation only for temporary compatibility seams.
- Add abstractions/patterns only when they clearly improve code organization, readability, and local reasoning boundaries. Do not add patterns from irrelevant contexts (for example distributed-systems patterns) when they are not required for this modularization work.

## Data Modularization Checkpoints
- Treat `docs/plans/modularization_plan.md` as the execution source of truth for migration phases and end-state rules.
- New shared/public storage APIs should be domain/value/service oriented rather than exposing Realm objects, GRDB records, rows, or query builders as the caller surface.
- Canonical route/reference models remain domain-shaped (`Route`, `RouteWaypoint`, `ReferenceEntity`) rather than backend-derived types.
- Shared storage implementations may use GRDB when that aligns with the migration plan, but feature/business logic, serialization, and import/export flows should not become GRDB-shaped.
- App-owned stores/loaders remain the default UI observation boundary; views should not bind directly to backend rows/records as the default pattern.
- First-waypoint coordinate hydration, temporary destination mutation, and other persistence-specific mutation details should stay storage-local behind the new shared storage services.
- Route persistence errors exposed outside storage should stay boundary-neutral (`RouteDataError`), not backend-branded.
- Packaging direction: keep `apps/common` portable (`SSGeo`, `SSLanguage`, `SSDataDomain`, `SSDataContracts`), allow shared GRDB-backed storage where it truly belongs, and keep iOS-only bridge/support code in the local `SoundscapeIOS` package.
- Realm remains temporary migration infrastructure only; any new direct dependency on Realm object models or cache/search helpers outside infrastructure is a boundary regression, and even infrastructure-local Realm code should be moving toward importer-only scope and deletion.
- Keep concrete backend construction out of general registry/composition helpers unless the migration plan explicitly calls for it.
- Shared route/marker/location parameter models, `UniversalLinkParameters`, and universal-link path/version/component parsing types now live in `apps/common/Sources/SSDataContracts`; keep only runtime managers/handlers and other app-specific behavior in `apps/ios`.
- The portable `MarkerParameters.init(entity:markerId:estimatedAddress:nickname:annotation:lastUpdatedDate:)` helper and `EntityParameterRepresentablePOI` support protocol live in `apps/common/Sources/SSDataContracts`; do not duplicate that payload-assembly logic back into app or Realm package-support files.
- Imported `LocationParameters` entity materialization now goes through `StorageServiceRegistry.pointsOfInterest.materializePointOfInterest(from:)`; do not reintroduce direct serialization-layer calls to `GDASpatialDataResultEntity.addOrUpdateSpatialCacheEntity(...)`.
- `MarkerParameters(markerId:)`, `MarkerParameters(entity:)`, and route-parameter serialization now resolve persisted marker data through async `SpatialDataContract` reads (typically `DataContractRegistry.spatialData`); do not reintroduce synchronous `LocationDetailStoreAdapter` lookups in serialization code.
- Serialization should determine shareable entity payloads through protocol-based POI capabilities rather than direct casts to infrastructure types like `GDASpatialDataResultEntity`.
- `LocationDetail.updateLastSelectedDate()` now routes marker/POI selection writes through `DataContractRegistry.spatialData`; do not reintroduce direct `LocationDetailStoreAdapter` selection writes from non-infrastructure code.
- Route sharing should serialize from the already-loaded `RouteDetail`/`LocationDetail` surface when possible instead of synchronously re-querying persistence for share payload assembly.
- `RouteDetail` waypoint hydration for database/cache-backed routes now resolves through async `SpatialDataContract` reads; do not add new route UI paths that depend on `RouteWaypoint.asLocationDetail` or `LocationDetail(markerId:)` for production persistence reads.
- Route first-waypoint fallback coordinate resolution and imported-route waypoint comparison should use persisted marker IDs or imported `ReferenceEntity` coordinates directly; do not reintroduce `RouteWaypoint.asLocationDetail` for those helpers.
- `RouteWaypoint.asLocationDetail` has been removed, and the sync `LocationDetail.init?(markerId:)` / `init?(entityId:)` loaders are deprecated compatibility seams; new persisted detail loading should use the async `LocationDetail.load(...)` entry points.
- Search/nearby/home/current-location flows should prefer the async `LocationDetail.load(entity:)` / `LocationDetail.load(location:)` builders so marker state is pre-resolved through `DataContractRegistry.spatialData` instead of falling back to sync `LocationDetail` cache/entity lookups later.
- `VectorTile` and `GDAJSONObject` now live in `apps/common/Sources/SSDataContracts`; keep the iOS helper file as a CoreLocation shim only, and do not reintroduce the old Objective-C bridge.
- `GeometryType`, the raw GeoJSON coordinate-shape aliases, and the shared `GeoJSONGeometryParser` now live in `apps/common/Sources/SSDataContracts`; keep `GeometryUtils` and `GeoJsonGeometry` in `apps/ios` only as compatibility wrappers over that shared parser plus app-specific model behavior.
- `POI`, `GenericLocation`, `SuperCategory`, portable POI equality/matching, type/filter/sort/queue/query helpers, and generic `[POI]` array helper logic now live in `apps/common/Sources/SSDataDomain`; keep only Realm keys, CoreLocation conveniences/bridges, quadrant-specific wrappers, and glyph/audio presentation mapping in `apps/ios`.
- `SoundscapeIOSData` is the package-owned home for the remaining iOS-only `POI`/`Road`/`GenericLocation`/`VectorTile`/`Locatable`/`Localizable` bridge shims; keep app-owned files such as `SuperCategory.swift` focused on presentation-only extensions like glyph mapping.
- `SoundscapeIOSData` also owns the iOS-specialized async storage contract family; do not move those protocol definitions back into `SoundscapeIOSRealm` or app target files.
- `SoundscapeIOSRealm` is still the current package target for the temporary Realm migration/removal slice; treat it as disposable infrastructure rather than the long-term caller surface.
- Use `@testable import SoundscapeIOSRealm` for backend-internal coverage while Realm remains in the tree instead of widening backend internals permanently.
- Treat stale app-side `import SoundscapeIOSRealm` lines as migration debt: if an app-owned file no longer references package symbols, remove the import.
- Do not add new app-owned convenience APIs that depend on the central Realm alias/runtime hub when a domain/projection/service replacement is feasible.
- Default spatial search/geocoder bootstrap and similar backend setup hooks should stay backend-owned while Realm remains in place; do not widen app launch coupling to backend internals, and do not add new non-importer responsibilities to that Realm bootstrap path.
- `Quadrant`, `CompassDirection`, the shared heading-to-quadrant bucketing logic, the portable path/centroid helpers, and the shared Web-Mercator projection/closest-edge/polygon-containment math now live in `apps/common/Sources/SSGeo`; keep `GeometryUtils` and `VectorTile` as wrappers only where app- or contract-specific compatibility is still required.
- Shared distance/direction/intersection/street-address/cardinal-movement/location-summary localization helper keys are owned by `SSLanguage`; do not duplicate those key families back into `apps/ios/GuideDogs/Assets/Localization/**`.
- `SSLanguage` call sites in `apps/ios` now import the module directly for portable types; keep iOS wrappers only where app-locale defaults, `AppContext`, or Apple-framework bridging are still required.
- `apps/ios/Package.swift` is a real local Swift package (`SoundscapeIOS`), but its existence does not mean the entire iOS app or the audited Realm backend candidate is ready to move wholesale; keep extraction boundaries explicit per product/target.
- Current validation default for modularization slices is low-noise output (`--output quiet`).
- Known local full-suite non-blocking failures remain `AudioEngineTest.testDiscreteAudio2DSimple` and `AudioEngineTest.testDiscreteAudio2DSeveral`.

## Compatibility Seam Policy
- Temporary compatibility APIs (for example sync wrappers around async-first contracts) must be explicitly marked deprecated with `@available(*, deprecated, message: "...")`.
- Deprecation messages should point to the preferred replacement API (for example async contract surface) so callsites are easy to migrate.
- When adding or removing a temporary compatibility seam, update `docs/plans/modularization_plan.md` with current status and intended removal direction.
