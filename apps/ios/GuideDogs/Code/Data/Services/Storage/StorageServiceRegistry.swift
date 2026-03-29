//
//  StorageServiceRegistry.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import CoreLocation
import struct SSDataContracts.AddressCacheRecord
import SSDataDomain
import SoundscapeIOSData

@MainActor
struct StorageSpatialGraph {
    private let backingServiceTypeValue: Any.Type
    private let pointOfInterestByKey: (String?) async -> POI?
    private let roadByKey: (String) async -> Road?
    private let roadTypeForKey: (String) async -> String?
    private let roadIsRoundaboutForKey: (String) async -> Bool
    private let intersectionsForRoadKey: (String) async -> [Intersection]
    private let roadsForIntersectionKey: (String) async -> [Road]
    private let roadCoordinatesForKey: (String) async -> [CLLocationCoordinate2D]?
    private let markersNearCoordinate: (CLLocationCoordinate2D, CLLocationDistance) async -> [ReferenceEntity]
    private let tileSnapshotsAroundLocation: (CLLocation, CLLocationDistance, UInt) async -> [SpatialDataTileSnapshot]
    private let genericLocationsNearLocation: (CLLocation, CLLocationDistance?) async -> [POI]

    init(
        backingServiceType: Any.Type,
        pointOfInterestByKey: @escaping (String?) async -> POI?,
        roadByKey: @escaping (String) async -> Road?,
        roadTypeForKey: @escaping (String) async -> String?,
        roadIsRoundaboutForKey: @escaping (String) async -> Bool,
        intersectionsForRoadKey: @escaping (String) async -> [Intersection],
        roadsForIntersectionKey: @escaping (String) async -> [Road],
        roadCoordinatesForKey: @escaping (String) async -> [CLLocationCoordinate2D]?,
        markersNearCoordinate: @escaping (CLLocationCoordinate2D, CLLocationDistance) async -> [ReferenceEntity],
        tileSnapshotsAroundLocation: @escaping (CLLocation, CLLocationDistance, UInt) async -> [SpatialDataTileSnapshot],
        genericLocationsNearLocation: @escaping (CLLocation, CLLocationDistance?) async -> [POI]
    ) {
        backingServiceTypeValue = backingServiceType
        self.pointOfInterestByKey = pointOfInterestByKey
        self.roadByKey = roadByKey
        self.roadTypeForKey = roadTypeForKey
        self.roadIsRoundaboutForKey = roadIsRoundaboutForKey
        self.intersectionsForRoadKey = intersectionsForRoadKey
        self.roadsForIntersectionKey = roadsForIntersectionKey
        self.roadCoordinatesForKey = roadCoordinatesForKey
        self.markersNearCoordinate = markersNearCoordinate
        self.tileSnapshotsAroundLocation = tileSnapshotsAroundLocation
        self.genericLocationsNearLocation = genericLocationsNearLocation
    }

    var backingServiceType: Any.Type {
        backingServiceTypeValue
    }

    func pointOfInterest(byKey key: String?) async -> POI? {
        await pointOfInterestByKey(key)
    }

    func road(byKey key: String) async -> Road? {
        await roadByKey(key)
    }

    func roadType(forKey key: String) async -> String? {
        await roadTypeForKey(key)
    }

    func roadIsRoundabout(forKey key: String) async -> Bool {
        await roadIsRoundaboutForKey(key)
    }

    func intersections(forRoadKey key: String) async -> [Intersection] {
        await intersectionsForRoadKey(key)
    }

    func roads(forIntersectionKey key: String) async -> [Road] {
        await roadsForIntersectionKey(key)
    }

    func roadCoordinates(forKey key: String) async -> [CLLocationCoordinate2D]? {
        await roadCoordinatesForKey(key)
    }

    func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) async -> [ReferenceEntity] {
        await markersNearCoordinate(coordinate, range)
    }

    func tileSnapshots(around location: CLLocation, radius: CLLocationDistance, zoomLevel: UInt) async -> [SpatialDataTileSnapshot] {
        await tileSnapshotsAroundLocation(location, radius, zoomLevel)
    }

    func genericLocations(near location: CLLocation, range: CLLocationDistance?) async -> [POI] {
        await genericLocationsNearLocation(location, range)
    }
}

struct StorageSpatialCache: @unchecked Sendable {
    private let backingServiceTypeValue: Any.Type
    private let clearCacheFilesBlock: @MainActor () -> Bool
    private let tileFetchStatusBlock: @MainActor (VectorTile) throws -> SpatialCacheTileFetchStatus
    private let storeFetchedTileBlock: @MainActor (VectorTile, [String: Any], String, SuperCategories) throws -> Void
    private let trackedTilesBlock: @MainActor (UInt, CLLocationCoordinate2D?) -> Set<VectorTile>
    private let refreshCachedTileBlock: @MainActor (VectorTile) throws -> Void
    private let expireCachedTilesBlock: @MainActor () throws -> Void
    private let cachedTileETagBlock: (VectorTile) throws -> String

    init(
        backingServiceType: Any.Type,
        clearCacheFiles: @escaping @MainActor () -> Bool,
        tileFetchStatus: @escaping @MainActor (VectorTile) throws -> SpatialCacheTileFetchStatus,
        storeFetchedTile: @escaping @MainActor (VectorTile, [String: Any], String, SuperCategories) throws -> Void,
        trackedTiles: @escaping @MainActor (UInt, CLLocationCoordinate2D?) -> Set<VectorTile>,
        refreshCachedTile: @escaping @MainActor (VectorTile) throws -> Void,
        expireCachedTiles: @escaping @MainActor () throws -> Void,
        cachedTileETag: @escaping (VectorTile) throws -> String
    ) {
        backingServiceTypeValue = backingServiceType
        clearCacheFilesBlock = clearCacheFiles
        tileFetchStatusBlock = tileFetchStatus
        storeFetchedTileBlock = storeFetchedTile
        trackedTilesBlock = trackedTiles
        refreshCachedTileBlock = refreshCachedTile
        expireCachedTilesBlock = expireCachedTiles
        cachedTileETagBlock = cachedTileETag
    }

    var backingServiceType: Any.Type {
        backingServiceTypeValue
    }

    @MainActor
    func clearCacheFiles() -> Bool {
        clearCacheFilesBlock()
    }

    @MainActor
    func tileFetchStatus(for tile: VectorTile) throws -> SpatialCacheTileFetchStatus {
        try tileFetchStatusBlock(tile)
    }

    @MainActor
    func storeFetchedTile(
        _ tile: VectorTile,
        parsedData json: [String: Any],
        etag: String,
        superCategories: SuperCategories
    ) throws {
        try storeFetchedTileBlock(tile, json, etag, superCategories)
    }

    @MainActor
    func trackedTiles(at zoomLevel: UInt, destinationCoordinate: CLLocationCoordinate2D?) -> Set<VectorTile> {
        trackedTilesBlock(zoomLevel, destinationCoordinate)
    }

    @MainActor
    func refreshCachedTile(_ tile: VectorTile) throws {
        try refreshCachedTileBlock(tile)
    }

    @MainActor
    func expireCachedTiles() throws {
        try expireCachedTilesBlock()
    }

    func cachedTileETag(for tile: VectorTile) throws -> String {
        try cachedTileETagBlock(tile)
    }
}

@MainActor
struct StorageRoutes {
    private let backingServiceTypeValue: Any.Type
    private let routesBlock: () async -> [Route]
    private let routeIDsBlock: (StorageListSortOrder, SSGeoLocation?) async -> [String]
    private let routeByIDBlock: (String) async -> Route?
    private let routeMetadataByIDBlock: (String) async -> RouteReadMetadata?
    private let routeParametersByIDBlock: (String, RouteParameters.Context) async -> RouteParameters?
    private let routeParametersForRouteBlock: (Route, RouteParameters.Context) async -> RouteParameters?
    private let routeParametersForBackupBlock: () async -> [RouteParameters]
    private let firstWaypointCoordinateBlock: ([RouteWaypointParameters]) async -> CLLocationCoordinate2D?
    private let containsRouteBlock: (String) async -> Bool
    private let addRouteBlock: (RoutePersistenceRequest) async throws -> Void
    private let updateRouteBlock: (String, RoutePersistenceRequest) async throws -> Void
    private let importRouteBlock: (Route, RoutePersistenceRequest) async throws -> Void
    private let importRouteFromCloudBlock: (Route) async throws -> Void
    private let markRouteSelectedBlock: (String) async throws -> Void
    private let deleteRouteBlock: (String) async throws -> Void
    private let removeAllRoutesBlock: () async throws -> Void
    private let reversedRouteFactory: (Route) async throws -> Route?

    init(
        backingServiceType: Any.Type,
        routes: @escaping () async -> [Route],
        routeIDs: @escaping (StorageListSortOrder, SSGeoLocation?) async -> [String],
        routeByID: @escaping (String) async -> Route?,
        routeMetadataByID: @escaping (String) async -> RouteReadMetadata?,
        routeParametersByID: @escaping (String, RouteParameters.Context) async -> RouteParameters?,
        routeParametersForRoute: @escaping (Route, RouteParameters.Context) async -> RouteParameters?,
        routeParametersForBackup: @escaping () async -> [RouteParameters],
        firstWaypointCoordinate: @escaping ([RouteWaypointParameters]) async -> CLLocationCoordinate2D?,
        containsRoute: @escaping (String) async -> Bool,
        addRoute: @escaping (RoutePersistenceRequest) async throws -> Void,
        updateRoute: @escaping (String, RoutePersistenceRequest) async throws -> Void,
        importRoute: @escaping (Route, RoutePersistenceRequest) async throws -> Void,
        importRouteFromCloud: @escaping (Route) async throws -> Void,
        markRouteSelected: @escaping (String) async throws -> Void,
        deleteRoute: @escaping (String) async throws -> Void,
        removeAllRoutes: @escaping () async throws -> Void,
        reversedRouteFactory: @escaping (Route) async throws -> Route?
    ) {
        backingServiceTypeValue = backingServiceType
        routesBlock = routes
        routeIDsBlock = routeIDs
        routeByIDBlock = routeByID
        routeMetadataByIDBlock = routeMetadataByID
        routeParametersByIDBlock = routeParametersByID
        routeParametersForRouteBlock = routeParametersForRoute
        routeParametersForBackupBlock = routeParametersForBackup
        firstWaypointCoordinateBlock = firstWaypointCoordinate
        containsRouteBlock = containsRoute
        addRouteBlock = addRoute
        updateRouteBlock = updateRoute
        importRouteBlock = importRoute
        importRouteFromCloudBlock = importRouteFromCloud
        markRouteSelectedBlock = markRouteSelected
        deleteRouteBlock = deleteRoute
        removeAllRoutesBlock = removeAllRoutes
        self.reversedRouteFactory = reversedRouteFactory
    }

    var backingServiceType: Any.Type {
        backingServiceTypeValue
    }

    func routes() async -> [Route] {
        await routesBlock()
    }

    func routeIDs(sortedBy sortOrder: StorageListSortOrder, userLocation: SSGeoLocation?) async -> [String] {
        await routeIDsBlock(sortOrder, userLocation)
    }

    func route(byID id: String) async -> Route? {
        await routeByIDBlock(id)
    }

    func routeMetadata(byID id: String) async -> RouteReadMetadata? {
        await routeMetadataByIDBlock(id)
    }

    func routeParameters(byID id: String, context: RouteParameters.Context) async -> RouteParameters? {
        await routeParametersByIDBlock(id, context)
    }

    func routeParameters(for route: Route, context: RouteParameters.Context) async -> RouteParameters? {
        await routeParametersForRouteBlock(route, context)
    }

    func routeParametersForBackup() async -> [RouteParameters] {
        await routeParametersForBackupBlock()
    }

    func firstWaypointCoordinate(for waypoints: [RouteWaypointParameters]) async -> CLLocationCoordinate2D? {
        await firstWaypointCoordinateBlock(waypoints)
    }

    func containsRoute(id: String) async -> Bool {
        await containsRouteBlock(id)
    }

    func addRoute(_ request: RoutePersistenceRequest) async throws {
        try await addRouteBlock(request)
    }

    func updateRoute(id: String, with request: RoutePersistenceRequest) async throws {
        try await updateRouteBlock(id, request)
    }

    func importRoute(_ route: Route, with request: RoutePersistenceRequest) async throws {
        try await importRouteBlock(route, request)
    }

    func importRouteFromCloud(_ route: Route) async throws {
        try await importRouteFromCloudBlock(route)
    }

    func markRouteSelected(id: String) async throws {
        try await markRouteSelectedBlock(id)
    }

    func deleteRoute(id: String) async throws {
        try await deleteRouteBlock(id)
    }

    func removeAllRoutes() async throws {
        try await removeAllRoutesBlock()
    }

    func createReversedRoute(from route: Route) async throws -> Route? {
        try await reversedRouteFactory(route)
    }
}

@MainActor
struct StorageReferences {
    private let backingServiceTypeValue: Any.Type
    private let referenceEntitiesBlock: () async -> [ReferenceEntity]
    private let referenceEntityByIDBlock: (String) async -> ReferenceEntity?
    private let referenceEntityByEntityKeyBlock: (String) async -> ReferenceEntity?
    private let referenceEntityByCoordinateBlock: (SSGeoCoordinate) async -> ReferenceEntity?
    private let referenceEntityByGenericLocationBlock: (GenericLocation) async -> ReferenceEntity?
    private let referenceMetadataByIDBlock: (String) async -> ReferenceReadMetadata?
    private let markerParametersByIDBlock: (String) async -> MarkerParameters?
    private let markerParametersForEntityBlock: (POI) async -> MarkerParameters?
    private let markerParametersForBackupBlock: () async -> [MarkerParameters]
    private let cachedAddressRecordsBlock: () async -> [AddressCacheRecord]
    private let referenceMetadataExistsBlock: (String) async -> Bool
    private let routeNamesContainingMarkerIDBlock: (String) async -> [String]
    private let addReferenceEntityByKeyBlock: (String, String?, String?, String?) async throws -> String
    private let addReferenceEntityLocationBlock: (GenericLocation, String?, String?, String?) async throws -> String
    private let addTemporaryReferenceEntityByKeyBlock: (String, String?) async throws -> String
    private let addTemporaryReferenceEntityLocationBlock: (GenericLocation, String?, String?) async throws -> String
    private let updateReferenceEntityBlock: (String, SSGeoCoordinate?, String?, String?, String?) async throws -> Void
    private let importReferenceEntityFromCloudBlock: (MarkerParameters, POI) async throws -> Void
    private let markReferenceEntitySelectedBlock: (String) async throws -> Void
    private let setReferenceEntityTemporaryBlock: (String, Bool) async throws -> Void
    private let removeReferenceEntityBlock: (String) async throws -> Void
    private let removeTemporaryReferenceEntitiesBlock: () async throws -> Void
    private let removeAllReferenceEntitiesBlock: () async throws -> Void
    private let restoreCachedAddressesBlock: ([AddressCacheRecord]) async throws -> Void
    private let cleanCorruptReferenceEntitiesBlock: () async throws -> Void
    private let clearNewReferenceEntitiesAndRoutesBlock: () async throws -> Void

    init(
        backingServiceType: Any.Type,
        referenceEntities: @escaping () async -> [ReferenceEntity],
        referenceEntityByID: @escaping (String) async -> ReferenceEntity?,
        referenceEntityByEntityKey: @escaping (String) async -> ReferenceEntity?,
        referenceEntityByCoordinate: @escaping (SSGeoCoordinate) async -> ReferenceEntity?,
        referenceEntityByGenericLocation: @escaping (GenericLocation) async -> ReferenceEntity?,
        referenceMetadataByID: @escaping (String) async -> ReferenceReadMetadata?,
        markerParametersByID: @escaping (String) async -> MarkerParameters?,
        markerParametersForEntity: @escaping (POI) async -> MarkerParameters?,
        markerParametersForBackup: @escaping () async -> [MarkerParameters],
        cachedAddressRecords: @escaping () async -> [AddressCacheRecord],
        referenceMetadataExists: @escaping (String) async -> Bool,
        routeNamesContainingMarkerID: @escaping (String) async -> [String],
        addReferenceEntityByKey: @escaping (String, String?, String?, String?) async throws -> String,
        addReferenceEntityLocation: @escaping (GenericLocation, String?, String?, String?) async throws -> String,
        addTemporaryReferenceEntityByKey: @escaping (String, String?) async throws -> String,
        addTemporaryReferenceEntityLocation: @escaping (GenericLocation, String?, String?) async throws -> String,
        updateReferenceEntity: @escaping (String, SSGeoCoordinate?, String?, String?, String?) async throws -> Void,
        importReferenceEntityFromCloud: @escaping (MarkerParameters, POI) async throws -> Void,
        markReferenceEntitySelected: @escaping (String) async throws -> Void,
        setReferenceEntityTemporary: @escaping (String, Bool) async throws -> Void,
        removeReferenceEntity: @escaping (String) async throws -> Void,
        removeTemporaryReferenceEntities: @escaping () async throws -> Void,
        removeAllReferenceEntities: @escaping () async throws -> Void,
        restoreCachedAddresses: @escaping ([AddressCacheRecord]) async throws -> Void,
        cleanCorruptReferenceEntities: @escaping () async throws -> Void,
        clearNewReferenceEntitiesAndRoutes: @escaping () async throws -> Void
    ) {
        backingServiceTypeValue = backingServiceType
        referenceEntitiesBlock = referenceEntities
        referenceEntityByIDBlock = referenceEntityByID
        referenceEntityByEntityKeyBlock = referenceEntityByEntityKey
        referenceEntityByCoordinateBlock = referenceEntityByCoordinate
        referenceEntityByGenericLocationBlock = referenceEntityByGenericLocation
        referenceMetadataByIDBlock = referenceMetadataByID
        markerParametersByIDBlock = markerParametersByID
        markerParametersForEntityBlock = markerParametersForEntity
        markerParametersForBackupBlock = markerParametersForBackup
        cachedAddressRecordsBlock = cachedAddressRecords
        referenceMetadataExistsBlock = referenceMetadataExists
        routeNamesContainingMarkerIDBlock = routeNamesContainingMarkerID
        addReferenceEntityByKeyBlock = addReferenceEntityByKey
        addReferenceEntityLocationBlock = addReferenceEntityLocation
        addTemporaryReferenceEntityByKeyBlock = addTemporaryReferenceEntityByKey
        addTemporaryReferenceEntityLocationBlock = addTemporaryReferenceEntityLocation
        updateReferenceEntityBlock = updateReferenceEntity
        importReferenceEntityFromCloudBlock = importReferenceEntityFromCloud
        markReferenceEntitySelectedBlock = markReferenceEntitySelected
        setReferenceEntityTemporaryBlock = setReferenceEntityTemporary
        removeReferenceEntityBlock = removeReferenceEntity
        removeTemporaryReferenceEntitiesBlock = removeTemporaryReferenceEntities
        removeAllReferenceEntitiesBlock = removeAllReferenceEntities
        restoreCachedAddressesBlock = restoreCachedAddresses
        cleanCorruptReferenceEntitiesBlock = cleanCorruptReferenceEntities
        clearNewReferenceEntitiesAndRoutesBlock = clearNewReferenceEntitiesAndRoutes
    }

    var backingServiceType: Any.Type {
        backingServiceTypeValue
    }

    func referenceEntities() async -> [ReferenceEntity] {
        await referenceEntitiesBlock()
    }

    func referenceEntity(byID id: String) async -> ReferenceEntity? {
        await referenceEntityByIDBlock(id)
    }

    func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? {
        await referenceEntityByEntityKeyBlock(key)
    }

    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? {
        await referenceEntityByCoordinateBlock(coordinate)
    }

    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? {
        await referenceEntityByGenericLocationBlock(location)
    }

    func referenceMetadata(byID id: String) async -> ReferenceReadMetadata? {
        await referenceMetadataByIDBlock(id)
    }

    func markerParameters(byID id: String) async -> MarkerParameters? {
        await markerParametersByIDBlock(id)
    }

    func markerParameters(for entity: POI) async -> MarkerParameters? {
        await markerParametersForEntityBlock(entity)
    }

    func markerParametersForBackup() async -> [MarkerParameters] {
        await markerParametersForBackupBlock()
    }

    func cachedAddressRecords() async -> [AddressCacheRecord] {
        await cachedAddressRecordsBlock()
    }

    func referenceMetadataExists(id: String) async -> Bool {
        await referenceMetadataExistsBlock(id)
    }

    func routeNames(containingMarkerID markerID: String) async -> [String] {
        await routeNamesContainingMarkerIDBlock(markerID)
    }

    func addReferenceEntity(entityKey: String, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        try await addReferenceEntityByKeyBlock(entityKey, nickname, estimatedAddress, annotation)
    }

    func addReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        try await addReferenceEntityLocationBlock(location, nickname, estimatedAddress, annotation)
    }

    func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String {
        try await addTemporaryReferenceEntityByKeyBlock(entityKey, estimatedAddress)
    }

    func addTemporaryReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?) async throws -> String {
        try await addTemporaryReferenceEntityLocationBlock(location, nickname, estimatedAddress)
    }

    func updateReferenceEntity(
        id: String,
        location: SSGeoCoordinate?,
        nickname: String?,
        estimatedAddress: String?,
        annotation: String?
    ) async throws {
        try await updateReferenceEntityBlock(id, location, nickname, estimatedAddress, annotation)
    }

    func importReferenceEntityFromCloud(markerParameters: MarkerParameters, entity: POI) async throws {
        try await importReferenceEntityFromCloudBlock(markerParameters, entity)
    }

    func markReferenceEntitySelected(id: String) async throws {
        try await markReferenceEntitySelectedBlock(id)
    }

    func setReferenceEntityTemporary(id: String, temporary: Bool) async throws {
        try await setReferenceEntityTemporaryBlock(id, temporary)
    }

    func removeReferenceEntity(id: String) async throws {
        try await removeReferenceEntityBlock(id)
    }

    func removeTemporaryReferenceEntities() async throws {
        try await removeTemporaryReferenceEntitiesBlock()
    }

    func removeAllReferenceEntities() async throws {
        try await removeAllReferenceEntitiesBlock()
    }

    func restoreCachedAddresses(_ addresses: [AddressCacheRecord]) async throws {
        try await restoreCachedAddressesBlock(addresses)
    }

    func cleanCorruptReferenceEntities() async throws {
        try await cleanCorruptReferenceEntitiesBlock()
    }

    func clearNewReferenceEntitiesAndRoutes() async throws {
        try await clearNewReferenceEntitiesAndRoutesBlock()
    }
}

@MainActor
struct StoragePointsOfInterest {
    private let backingServiceTypeValue: Any.Type
    private let pointOfInterestByKey: (String) async -> POI?
    private let recentlySelectedPointsOfInterestBlock: () async -> [POI]
    private let estimatedAddressNearLocation: (SSGeoLocation) async -> EstimatedAddressReadData?
    private let markPointOfInterestSelectedBlock: (String) async throws -> Void
    private let materializePointOfInterestBlock: (LocationParameters) async throws -> POI

    init(
        backingServiceType: Any.Type,
        pointOfInterestByKey: @escaping (String) async -> POI?,
        recentlySelectedPointsOfInterest: @escaping () async -> [POI],
        estimatedAddressNearLocation: @escaping (SSGeoLocation) async -> EstimatedAddressReadData?,
        markPointOfInterestSelected: @escaping (String) async throws -> Void,
        materializePointOfInterest: @escaping (LocationParameters) async throws -> POI
    ) {
        backingServiceTypeValue = backingServiceType
        self.pointOfInterestByKey = pointOfInterestByKey
        recentlySelectedPointsOfInterestBlock = recentlySelectedPointsOfInterest
        self.estimatedAddressNearLocation = estimatedAddressNearLocation
        markPointOfInterestSelectedBlock = markPointOfInterestSelected
        materializePointOfInterestBlock = materializePointOfInterest
    }

    var backingServiceType: Any.Type {
        backingServiceTypeValue
    }

    func pointOfInterest(byKey key: String) async -> POI? {
        await pointOfInterestByKey(key)
    }

    func recentlySelectedPointsOfInterest() async -> [POI] {
        await recentlySelectedPointsOfInterestBlock()
    }

    func estimatedAddress(near location: SSGeoLocation) async -> EstimatedAddressReadData? {
        await estimatedAddressNearLocation(location)
    }

    func markPointOfInterestSelected(entityKey: String) async throws {
        try await markPointOfInterestSelectedBlock(entityKey)
    }

    func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
        try await materializePointOfInterestBlock(location)
    }
}

@MainActor
struct StorageResolvedSpatialLookup {
    private let pointOfInterestByKey: (String) -> POI?
    private let intersectionsForRoadKey: (String) -> [Intersection]
    private let roadsForIntersectionKey: (String) -> [Road]

    init(
        pointOfInterestByKey: @escaping (String) -> POI?,
        intersectionsForRoadKey: @escaping (String) -> [Intersection],
        roadsForIntersectionKey: @escaping (String) -> [Road]
    ) {
        self.pointOfInterestByKey = pointOfInterestByKey
        self.intersectionsForRoadKey = intersectionsForRoadKey
        self.roadsForIntersectionKey = roadsForIntersectionKey
    }

    func pointOfInterest(byKey key: String) -> POI? {
        pointOfInterestByKey(key)
    }

    func intersections(forRoadKey key: String) -> [Intersection] {
        intersectionsForRoadKey(key)
    }

    func roads(forIntersectionKey key: String) -> [Road] {
        roadsForIntersectionKey(key)
    }
}

@MainActor
private struct StorageServiceDefaults {
    let spatialLookup: StorageResolvedSpatialLookup
    let spatialGraphRead: StorageSpatialGraph
    let routes: StorageRoutes
    let references: StorageReferences
    let pointsOfInterest: StoragePointsOfInterest
}

@MainActor
enum StorageServiceRegistry {
    nonisolated(unsafe) private static var installedSpatialCache: StorageSpatialCache?

    private static var loadedSpatialContext: SpatialDataContext? {
        UIRuntimeProviderRegistry.providers.uiSpatialDataContext() as? SpatialDataContext
    }

    private static var installedDefaults: StorageServiceDefaults?

    static func installDefaults(
        spatialCache: StorageSpatialCache,
        spatialLookup: StorageResolvedSpatialLookup,
        spatialGraphRead: StorageSpatialGraph,
        routeStorage: StorageRoutes,
        referenceStorage: StorageReferences,
        pointOfInterestStorage: StoragePointsOfInterest
    ) {
        installedSpatialCache = spatialCache
        installedDefaults = StorageServiceDefaults(
            spatialLookup: spatialLookup,
            spatialGraphRead: spatialGraphRead,
            routes: routeStorage,
            references: referenceStorage,
            pointsOfInterest: pointOfInterestStorage
        )
    }

    static func resetForTesting() {
        installedDefaults = nil
        installedSpatialCache = nil
    }

    static var spatialGraphRead: StorageSpatialGraph {
        requireInstalledDefaults().spatialGraphRead
    }

    nonisolated static var spatialCache: StorageSpatialCache {
        guard let installedSpatialCache else {
            preconditionFailure("StorageServiceRegistry spatial cache was used before installation")
        }

        return installedSpatialCache
    }

    static var routes: StorageRoutes {
        requireInstalledDefaults().routes
    }

    static var references: StorageReferences {
        requireInstalledDefaults().references
    }

    static var pointsOfInterest: StoragePointsOfInterest {
        requireInstalledDefaults().pointsOfInterest
    }

    static func resolvedPointOfInterest(byKey key: String?) -> POI? {
        guard let key else {
            return nil
        }

        return loadedSpatialContext?.loadedPointOfInterest(byKey: key)
            ?? requireInstalledDefaults().spatialLookup.pointOfInterest(byKey: key)
    }

    static func resolvedIntersections(forRoadKey key: String) -> [Intersection] {
        let loadedIntersections = loadedSpatialContext?.loadedIntersections(forRoadKey: key) ?? []
        return loadedIntersections.isEmpty
            ? requireInstalledDefaults().spatialLookup.intersections(forRoadKey: key)
            : loadedIntersections
    }

    static func resolvedRoads(forIntersectionKey key: String) -> [Road] {
        let loadedRoads = loadedSpatialContext?.loadedRoads(forIntersectionKey: key) ?? []
        return loadedRoads.isEmpty
            ? requireInstalledDefaults().spatialLookup.roads(forIntersectionKey: key)
            : loadedRoads
    }

    static func createReversedRoute(from route: Route) async throws -> Route? {
        try await routes.createReversedRoute(from: route)
    }

    private static func requireInstalledDefaults() -> StorageServiceDefaults {
        guard let installedDefaults else {
            preconditionFailure("StorageServiceRegistry defaults were used before installation")
        }

        return installedDefaults
    }
}

extension StorageListSortOrder {
    init(_ sortStyle: SortStyle) {
        switch sortStyle {
        case .alphanumeric:
            self = .alphanumeric
        case .distance:
            self = .distance
        }
    }
}
