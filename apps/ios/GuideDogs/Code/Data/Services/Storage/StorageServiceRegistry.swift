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

    init(service: any SpatialGraphReadService) {
        backingServiceTypeValue = type(of: service)
        pointOfInterestByKey = { key in
            await service.pointOfInterest(byKey: key)
        }
        roadByKey = { key in
            await service.road(byKey: key)
        }
        roadTypeForKey = { key in
            await service.roadType(forKey: key)
        }
        roadIsRoundaboutForKey = { key in
            await service.roadIsRoundabout(forKey: key)
        }
        intersectionsForRoadKey = { key in
            await service.intersections(forRoadKey: key)
        }
        roadsForIntersectionKey = { key in
            await service.roads(forIntersectionKey: key)
        }
        roadCoordinatesForKey = { key in
            await service.roadCoordinates(forKey: key)
        }
        markersNearCoordinate = { coordinate, range in
            await service.markersNear(coordinate, range: range)
        }
        tileSnapshotsAroundLocation = { location, radius, zoomLevel in
            await service.tileSnapshots(around: location, radius: radius, zoomLevel: zoomLevel)
        }
        genericLocationsNearLocation = { location, range in
            await service.genericLocations(near: location, range: range)
        }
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

    init(service: any SpatialCacheMaintenanceService) {
        backingServiceTypeValue = type(of: service)
        clearCacheFilesBlock = {
            service.clearCacheFiles()
        }
        tileFetchStatusBlock = { tile in
            try service.tileFetchStatus(for: tile)
        }
        storeFetchedTileBlock = { tile, json, etag, superCategories in
            try service.storeFetchedTile(tile, parsedData: json, etag: etag, superCategories: superCategories)
        }
        trackedTilesBlock = { zoomLevel, destinationCoordinate in
            service.trackedTiles(at: zoomLevel, destinationCoordinate: destinationCoordinate)
        }
        refreshCachedTileBlock = { tile in
            try service.refreshCachedTile(tile)
        }
        expireCachedTilesBlock = {
            try service.expireCachedTiles()
        }
        cachedTileETagBlock = { tile in
            try service.cachedTileETag(for: tile)
        }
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
        service: any RouteStorageService,
        reversedRouteFactory: @escaping (Route) async throws -> Route?
    ) {
        backingServiceTypeValue = type(of: service)
        routesBlock = {
            await service.routes()
        }
        routeIDsBlock = { sortOrder, userLocation in
            await service.routeIDs(sortedBy: sortOrder, userLocation: userLocation)
        }
        routeByIDBlock = { id in
            await service.route(byID: id)
        }
        routeMetadataByIDBlock = { id in
            await service.routeMetadata(byID: id)
        }
        routeParametersByIDBlock = { id, context in
            await service.routeParameters(byID: id, context: context)
        }
        routeParametersForRouteBlock = { route, context in
            await service.routeParameters(for: route, context: context)
        }
        routeParametersForBackupBlock = {
            await service.routeParametersForBackup()
        }
        firstWaypointCoordinateBlock = { waypoints in
            await service.firstWaypointCoordinate(for: waypoints)
        }
        containsRouteBlock = { id in
            await service.containsRoute(id: id)
        }
        addRouteBlock = { request in
            try await service.addRoute(request)
        }
        updateRouteBlock = { id, request in
            try await service.updateRoute(id: id, with: request)
        }
        importRouteBlock = { route, request in
            try await service.importRoute(route, with: request)
        }
        importRouteFromCloudBlock = { route in
            try await service.importRouteFromCloud(route)
        }
        markRouteSelectedBlock = { id in
            try await service.markRouteSelected(id: id)
        }
        deleteRouteBlock = { id in
            try await service.deleteRoute(id: id)
        }
        removeAllRoutesBlock = {
            try await service.removeAllRoutes()
        }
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

    init(service: any ReferenceStorageService) {
        backingServiceTypeValue = type(of: service)
        referenceEntitiesBlock = {
            await service.referenceEntities()
        }
        referenceEntityByIDBlock = { id in
            await service.referenceEntity(byID: id)
        }
        referenceEntityByEntityKeyBlock = { key in
            await service.referenceEntity(byEntityKey: key)
        }
        referenceEntityByCoordinateBlock = { coordinate in
            await service.referenceEntity(byCoordinate: coordinate)
        }
        referenceEntityByGenericLocationBlock = { location in
            await service.referenceEntity(byGenericLocation: location)
        }
        referenceMetadataByIDBlock = { id in
            await service.referenceMetadata(byID: id)
        }
        markerParametersByIDBlock = { id in
            await service.markerParameters(byID: id)
        }
        markerParametersForEntityBlock = { entity in
            await service.markerParameters(for: entity)
        }
        markerParametersForBackupBlock = {
            await service.markerParametersForBackup()
        }
        cachedAddressRecordsBlock = {
            await service.cachedAddressRecords()
        }
        referenceMetadataExistsBlock = { id in
            await service.referenceMetadataExists(id: id)
        }
        routeNamesContainingMarkerIDBlock = { markerID in
            await service.routeNames(containingMarkerID: markerID)
        }
        addReferenceEntityByKeyBlock = { entityKey, nickname, estimatedAddress, annotation in
            try await service.addReferenceEntity(
                entityKey: entityKey,
                nickname: nickname,
                estimatedAddress: estimatedAddress,
                annotation: annotation
            )
        }
        addReferenceEntityLocationBlock = { location, nickname, estimatedAddress, annotation in
            try await service.addReferenceEntity(
                location: location,
                nickname: nickname,
                estimatedAddress: estimatedAddress,
                annotation: annotation
            )
        }
        addTemporaryReferenceEntityByKeyBlock = { entityKey, estimatedAddress in
            try await service.addTemporaryReferenceEntity(entityKey: entityKey, estimatedAddress: estimatedAddress)
        }
        addTemporaryReferenceEntityLocationBlock = { location, nickname, estimatedAddress in
            try await service.addTemporaryReferenceEntity(
                location: location,
                nickname: nickname,
                estimatedAddress: estimatedAddress
            )
        }
        updateReferenceEntityBlock = { id, location, nickname, estimatedAddress, annotation in
            try await service.updateReferenceEntity(
                id: id,
                location: location,
                nickname: nickname,
                estimatedAddress: estimatedAddress,
                annotation: annotation
            )
        }
        importReferenceEntityFromCloudBlock = { markerParameters, entity in
            try await service.importReferenceEntityFromCloud(markerParameters: markerParameters, entity: entity)
        }
        markReferenceEntitySelectedBlock = { id in
            try await service.markReferenceEntitySelected(id: id)
        }
        setReferenceEntityTemporaryBlock = { id, temporary in
            try await service.setReferenceEntityTemporary(id: id, temporary: temporary)
        }
        removeReferenceEntityBlock = { id in
            try await service.removeReferenceEntity(id: id)
        }
        removeTemporaryReferenceEntitiesBlock = {
            try await service.removeTemporaryReferenceEntities()
        }
        removeAllReferenceEntitiesBlock = {
            try await service.removeAllReferenceEntities()
        }
        restoreCachedAddressesBlock = { addresses in
            try await service.restoreCachedAddresses(addresses)
        }
        cleanCorruptReferenceEntitiesBlock = {
            try await service.cleanCorruptReferenceEntities()
        }
        clearNewReferenceEntitiesAndRoutesBlock = {
            try await service.clearNewReferenceEntitiesAndRoutes()
        }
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

    init(service: any PointOfInterestStorageService) {
        backingServiceTypeValue = type(of: service)
        pointOfInterestByKey = { key in
            await service.pointOfInterest(byKey: key)
        }
        recentlySelectedPointsOfInterestBlock = {
            await service.recentlySelectedPointsOfInterest()
        }
        estimatedAddressNearLocation = { location in
            await service.estimatedAddress(near: location)
        }
        markPointOfInterestSelectedBlock = { entityKey in
            try await service.markPointOfInterestSelected(entityKey: entityKey)
        }
        materializePointOfInterestBlock = { location in
            try await service.materializePointOfInterest(from: location)
        }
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
        spatialCache: any SpatialCacheMaintenanceService,
        spatialLookup: StorageResolvedSpatialLookup,
        spatialGraphRead: any SpatialGraphReadService,
        routeStorage: any RouteStorageService,
        referenceStorage: any ReferenceStorageService,
        pointOfInterestStorage: any PointOfInterestStorageService,
        reversedRouteFactory: @escaping (Route) async throws -> Route?
    ) {
        installedSpatialCache = StorageSpatialCache(service: spatialCache)
        installedDefaults = StorageServiceDefaults(
            spatialLookup: spatialLookup,
            spatialGraphRead: StorageSpatialGraph(service: spatialGraphRead),
            routes: StorageRoutes(service: routeStorage, reversedRouteFactory: reversedRouteFactory),
            references: StorageReferences(service: referenceStorage),
            pointsOfInterest: StoragePointsOfInterest(service: pointOfInterestStorage)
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
