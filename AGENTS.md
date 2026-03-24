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
- `DataContractRegistry.spatialData` is the only app-facing storage ingress; keep read/write/maintenance capability protocols as implementation details rather than separate registry entry points.
- Realm implementation remains infrastructure-local under `apps/ios/GuideDogs/Code/Data/Infrastructure/Realm`.
- Current replaceability focus: Realm may remain in the iOS app target for now, but non-infrastructure code should reach storage only through `DataContractRegistry` contracts and shared value types.
- `SpatialDataCache` usage is confined to Realm infrastructure and the retired sync-store seam (`SpatialDataStoreRegistry`, `DefaultSpatialDataStore`, `SpatialDataStore`) must not be reintroduced.
- Marker cloud write/update paths are value-shaped (`MarkerParameters` updates, marker-ID deletes) rather than entity-shaped compatibility helpers.
- Shared POI-to-`MarkerParameters` payload assembly lives in `apps/common/Sources/SSDataContracts/MarkerParameters+POISerialization.swift`; keep only runtime-backed marker lookup wrappers and `ReferenceEntity` convenience shims in `apps/ios`.
- `apps/ios/Package.swift` is the real local `SoundscapeIOS` package. It exposes `SoundscapeIOSData` for iOS bridge/shim types and `SoundscapeIOSRealm` for the audited Realm backend slice; the app target and `UnitTests` consume both products explicitly.
- The specialized iOS storage contract family (`SpatialReadContract`, `SpatialWriteContract`, `SpatialMaintenanceWriteContract`, `SpatialDataContract`) now lives in `apps/ios/Sources/SoundscapeIOSData`; keep `SoundscapeIOSRealm` focused on backend implementations of those contracts rather than owning the app-facing protocol definitions.
- The contract-backed `MarkerParameters(markerId:using:)` and `RouteParameters(route:context:using:)` helper surface now lives in `apps/ios/Sources/SoundscapeIOSData`; keep backend-only `ReferenceEntity`-to-parameter shims local to the Realm backend instead of reintroducing another generic Realm support file.
- The app-facing Realm model surface should prefer public reads with backend/test-only mutation. Raw setter access on backend-owned models such as `GDASpatialDataResultEntity` and `Intersection` should stay package-internal unless a real non-test caller still needs to write through that property.
- App-owned files should import `SoundscapeIOSRealm` only when they directly use backend/runtime-hook symbols; remove stale package imports once a file depends only on app-owned code, behavior/runtime seams, `SoundscapeIOSData`, or shared modules.
- Apply the same rule to route presentation/import code: if a route UI/helper path only uses app-owned/shared `Route` helpers and `DataContractRegistry` contracts, it should not keep a historical `SoundscapeIOSRealm` import.
- Apply the same rule to location-detail and POI-table helpers: if a file only uses shared `ReferenceEntity` / `POI` aliases plus app-owned loaders/runtime seams, it should not keep a historical `SoundscapeIOSRealm` import.
- Apply the same rule to marker-only exploration flows: if a behavior path only uses app-owned data views and shared `ReferenceEntity` aliases, it should not keep a historical `SoundscapeIOSRealm` import.
- If a behavior file needs a backend-specific POI cast only for small marker/generic-POI semantics, move that cast into the app-owned POI/reference helper layer instead of keeping the behavior file directly coupled to `SoundscapeIOSRealm`.
- If app-owned files only need backend model names such as `Intersection` or `GDASpatialDataResultEntity`, prefer the central app-owned alias hub in `Data/Models/Temp Models/ReferenceEntity.swift` over repeating direct `SoundscapeIOSRealm` imports across behavior, preview, or geocoder files.
- Apply the same rule to app-owned `SpatialDataCacheRuntime` reads: if a non-infrastructure file only needs cache/runtime lookup hooks such as POI/intersection resolution, tile entity reads, marker-near queries, or cached ETag reads, prefer the central app-owned shim in `Data/Models/Temp Models/ReferenceEntity.swift` instead of importing `SoundscapeIOSRealm` directly in each caller.
- Apply the same rule to `SpatialDataContext`: route app-owned tile/cache fetch-status and tracked-tile calls through the central app-owned runtime shim rather than importing `SoundscapeIOSRealm` directly in that file.
- Apply the same rule to app startup/install wiring: keep the app-owned Realm bootstrap wrappers plus `RealmBackend.RuntimeIntegration.appContext(...)` adapter centralized in `Data/Infrastructure/Realm/DataContractRegistry+RealmDefaults.swift`, so `AppDelegate` and `AppContext` do not import `SoundscapeIOSRealm` just to prepare or install the backend.
- The current backend candidate boundary is enforced as `19` backend-ready Realm files, `3` runtime-owned files (`SpatialDataContext.swift`, `DataContractRegistry+RealmDefaults.swift`, `Samplable.swift`), and `5` package-support helpers. Use `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh` as the source of truth for that split.
- Tile-entity list access for app-owned view assembly now hangs off public `TileData` read-only accessors (`pointOfInterestEntities`, `roadEntities`, `intersectionEntities`) instead of `SpatialDataCacheRuntime`; keep tile/view aggregation on the `TileData` model surface rather than re-expanding the runtime helper API.
- When app-owned formatting or marker/detail logic only needs address semantics from a `POI`, prefer the narrow public `POI.isAddress` semantic over exporting or depending on package-side address snapshot helpers.
- When app-owned cache-reset or backup flows need cached-address payloads, prefer a contract-backed storage read such as `DataContractRegistry.spatialData.cachedAddressRecords()` instead of rebuilding those records from `ReferenceEntity` helper state in UI code.
- Keep cached-address snapshot assembly infrastructure-local inside `RealmSpatialReadContract.cachedAddressRecords()`; do not add reusable Realm-model helper properties just to project the same backup/reset payload shape elsewhere.
- The remaining near-term work is support-surface cleanup, not another broad extraction wave. Prioritize narrowing package-support/public helper surface in files such as `RealmPOISupport.swift`, `SpatialDataCache.swift`, and app-owned `Intersection` / road convenience wrappers before attempting any further package moves.
- The remaining iOS-only geometry/search support files needed by the backend candidate live under `apps/ios/GuideDogs/Code/Data/Infrastructure/Realm/Support`, with backend-side locale/logging/network access routed through `RealmBackendSupportRuntime`.
- Deep candidate inventories and historical rationale live in `docs/plans/artifacts/2026-03-11-realm-readiness-audit.md` and `docs/plans/artifacts/2026-03-11-realm-backend-candidate.md`; keep this file focused on current rules and execution defaults.
- Boundary rule: keep `apps/common` platform-agnostic. Do not import Apple UI/platform frameworks in `apps/common/Sources`.
- Boundary enforcement script: `bash apps/common/Scripts/check_forbidden_imports.sh`.
- Backend candidate enforcement script: `bash apps/ios/Scripts/ci/check_realm_backend_candidate.sh` (also verifies the `Soundscape` app target keeps explicit `SoundscapeIOSData` / `SoundscapeIOSRealm` package-product dependencies and framework links, that package-owned Realm files do not drift back into the app target's direct source build phase, and that app-owned `SoundscapeIOSRealm` fallback shims stay limited to the audited compatibility-file list).
- Package tests for extracted modules: `swift test --package-path apps/common -q` (redirect to a log unless diagnosing a failure).
- Package tests for iOS bridge modules: `swift test --package-path apps/ios -q` (redirect to a log unless diagnosing a failure).
- Package build for the first Realm backend product candidate: `swift build --package-path apps/ios --target SoundscapeIOSRealm`.

## Common Module Naming
- Use `SS` + concise domain noun for modules in `apps/common` (for example: `SSDataStructures`, `SSUniversalLinks`).
- Avoid `Soundscape*` prefixes and avoid generic names like `Core` or `Common` alone.
- Keep names short, domain-specific, and consistent with import usage in iOS targets.

## Plan Documents
- Active plans live in `docs/plans/`.
- Modularization progress is tracked in `docs/plans/modularization_plan.md`.
- `SSLanguage` extraction status and maintenance guidance live in `docs/plans/language_modularization_plan.md`.
- Stable target/boundary rules live in `docs/plans/data_modularization_north_star.md`.
- Each active plan must include: summary, scope, current status, progress updates, and next steps.
- After each implementation in plan scope, update the plan document in the same change with current progress and immediate next steps.
- Keep active plans current-state and decision-oriented; do not let them turn into append-only journals when the git history or plan artifacts already hold that detail.
- Put deep history and file-by-file readiness detail in `docs/plans/artifacts/**` rather than expanding this file or the active plan into a changelog.
- When a plan gets noisy or contradictory, rewrite it around the current trajectory instead of stacking another historical layer on top.
- After each plan step is complete and validation tests/scripts are successful, stage and commit the scoped changes before starting the next plan step.
- When modularization lands a new module, update both `docs/plans/modularization_plan.md` and this file's modularization status section (concisely).

## Execution Cadence
- Prefer meaningful scoped batches over one-helper-at-a-time churn. A good modularization step should usually remove or tighten an entire small boundary slice, not just a single trivial helper.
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
  - run the full local validation baseline when the change crosses broader runtime/build boundaries or when targeted checks reveal risk
- When multiple small cleanups obviously belong to the same boundary story, finish the whole slice first, then validate and document once.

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

`check_realm_backend_candidate.sh` also verifies the backend-owned runtime-hook declarations in `RealmBackendHooks.swift`, with hook usage isolated to `RealmBackend.swift`, `Route+Realm.swift`, and `RealmReferenceEntity.swift`, plus the Xcode project-side package cutover (`Soundscape` explicitly depends on/links `SoundscapeIOSData` and `SoundscapeIOSRealm`, package-owned Realm files stay out of the app target's direct sources list, and app-owned `#if !canImport(SoundscapeIOSRealm)` compatibility wrappers stay confined to the audited file list). The current checker boundary is `19` backend-ready Realm files, `3` runtime-owned files, and `5` package-support helpers; the former app-owned `SpatialDataRuntimeEntrypoints.swift` shell is gone, with the remaining destination-store adapter living alongside `DestinationManager`.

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
- Data read/write contract compatibility surfaces are removed from production; prefer the unified async `DataContractRegistry.spatialData` entry point, with split accessors used only for temporary compatibility coverage.
- Canonical route write APIs are domain-shaped: `SpatialWriteContract.addRoute(_ route: Route)` and `SpatialWriteContract.updateRoute(_ route: Route)`.
- First-waypoint coordinate hydration stays infrastructure-local behind route-focused Realm helpers.
- Destination temporary-marker mutation is persistence-local (`RealmReferenceEntity.setTemporary(id:temporary:)`).
- Data-infrastructure runtime facades (for example `RouteRuntime`) should stay within data infrastructure; behavior-layer callers should use behavior/UI runtime or delegate seams instead.
- Neutral app-layer wrappers such as spatial search/bootstrap/migration entry points should remain declaration-only outside infrastructure, with Realm-backed implementations owned from `Data/Infrastructure/Realm/**`.
- Route persistence errors exposed outside infrastructure should stay boundary-neutral (`RouteDataError`), not Realm-branded.
- Packaging direction: keep `apps/common` portable (`SSGeo`, `SSLanguage`, `SSDataDomain`, `SSDataContracts`), keep `DataContractRegistry` as the single composition root in `apps/ios`, use the local `SoundscapeIOS` package only for iOS-specific bridge/support modules, and do not use it as a dumping ground for runtime-neutral code that belongs in `apps/common`.
- Realm replaceability target: keep Realm in `apps/ios` until the caller surface is clean, but treat any new direct dependency on Realm object models or cache/search helpers outside infrastructure as a boundary regression.
- `DataContractRegistry` should store installed defaults, but concrete Realm adapter construction belongs in infrastructure-owned installer code (`configureWithRealmDefaults()`), not in the registry file itself.
- Shared route/marker/location parameter models, `UniversalLinkParameters`, and universal-link path/version/component parsing types now live in `apps/common/Sources/SSDataContracts`; keep only runtime managers/handlers and other app-specific behavior in `apps/ios`.
- The portable `MarkerParameters.init(entity:markerId:estimatedAddress:nickname:annotation:lastUpdatedDate:)` helper and `EntityParameterRepresentablePOI` support protocol live in `apps/common/Sources/SSDataContracts`; do not duplicate that payload-assembly logic back into app or Realm package-support files.
- Imported `LocationParameters` entity materialization now goes through `DataContractRegistry.spatialData.materializePointOfInterest(from:)`; do not reintroduce direct serialization-layer calls to `GDASpatialDataResultEntity.addOrUpdateSpatialCacheEntity(...)`.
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
- `SoundscapeIOSRealm` is the first physical package target for the audited Realm backend slice; during the extraction phase it intentionally stays in Swift 5 language mode so strict-concurrency issues surface as warnings while package-visibility and boundary work continues.
- Because `UnitTests` now consume `SoundscapeIOSRealm`, prefer `@testable import SoundscapeIOSRealm` for backend-internal/runtime-hook coverage instead of making additional Realm backend internals permanently public just for tests.
- Keep `GDASpatialDataResultEntity.key` / `name` / `superCategory` / `addressLine` and `Intersection.key` writable only inside `SoundscapeIOSRealm` or `@testable` coverage unless an app-facing write path is intentionally being added; app/runtime callers should treat those members as read-only surface.
- Treat stale app-side `import SoundscapeIOSRealm` lines as modularization debt: if an app-owned file no longer references package symbols, remove the import rather than preserving historical coupling noise.
- Apply the same rule to behavior-layer files: if a behavior/generator/wand path only needs app-owned behavior types and `SoundscapeIOSData`, it should not keep a historical `SoundscapeIOSRealm` import.
- When app-owned code needs persisted marker metadata by reference ID, prefer the canonical `SpatialDataCacheRuntime.referenceEntity(byID:) -> ReferenceEntity` read and derive POI/address behavior through `entityKey` plus generic `poi(by:)` lookup inside app-owned wrappers rather than reintroducing field-by-field runtime lookup methods or bespoke snapshot bags.
- Default spatial search/geocoder bootstrap now belongs to `RealmBackend.install(...)`; keep `SpatialDataCacheRuntime.configureDefaults()` as an internal/testable seam rather than a direct app-launch API.
- Realm default installation now rebuilds its default write adapters from the currently active `spatialRead` contract, so registry-level read overrides keep flowing through the Realm-backed write/maintenance paths without backend-owned `DataContractRegistry` reach-backs.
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
