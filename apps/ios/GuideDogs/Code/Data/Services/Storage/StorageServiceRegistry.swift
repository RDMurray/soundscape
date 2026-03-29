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
    private let service: any SpatialGraphReadService

    init(service: any SpatialGraphReadService) {
        self.service = service
    }

    var backingServiceType: Any.Type {
        type(of: service)
    }

    func pointOfInterest(byKey key: String?) async -> POI? {
        await service.pointOfInterest(byKey: key)
    }

    func road(byKey key: String) async -> Road? {
        await service.road(byKey: key)
    }

    func roadType(forKey key: String) async -> String? {
        await service.roadType(forKey: key)
    }

    func roadIsRoundabout(forKey key: String) async -> Bool {
        await service.roadIsRoundabout(forKey: key)
    }

    func intersections(forRoadKey key: String) async -> [Intersection] {
        await service.intersections(forRoadKey: key)
    }

    func roads(forIntersectionKey key: String) async -> [Road] {
        await service.roads(forIntersectionKey: key)
    }

    func roadCoordinates(forKey key: String) async -> [CLLocationCoordinate2D]? {
        await service.roadCoordinates(forKey: key)
    }

    func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) async -> [ReferenceEntity] {
        await service.markersNear(coordinate, range: range)
    }

    func tileSnapshots(around location: CLLocation, radius: CLLocationDistance, zoomLevel: UInt) async -> [SpatialDataTileSnapshot] {
        await service.tileSnapshots(around: location, radius: radius, zoomLevel: zoomLevel)
    }

    func genericLocations(near location: CLLocation, range: CLLocationDistance?) async -> [POI] {
        await service.genericLocations(near: location, range: range)
    }
}

struct StorageSpatialCache: @unchecked Sendable {
    private let service: any SpatialCacheMaintenanceService

    init(service: any SpatialCacheMaintenanceService) {
        self.service = service
    }

    var backingServiceType: Any.Type {
        type(of: service)
    }

    @MainActor
    func clearCacheFiles() -> Bool {
        service.clearCacheFiles()
    }

    @MainActor
    func tileFetchStatus(for tile: VectorTile) throws -> SpatialCacheTileFetchStatus {
        try service.tileFetchStatus(for: tile)
    }

    @MainActor
    func storeFetchedTile(
        _ tile: VectorTile,
        parsedData json: [String: Any],
        etag: String,
        superCategories: SuperCategories
    ) throws {
        try service.storeFetchedTile(tile, parsedData: json, etag: etag, superCategories: superCategories)
    }

    @MainActor
    func trackedTiles(at zoomLevel: UInt, destinationCoordinate: CLLocationCoordinate2D?) -> Set<VectorTile> {
        service.trackedTiles(at: zoomLevel, destinationCoordinate: destinationCoordinate)
    }

    @MainActor
    func refreshCachedTile(_ tile: VectorTile) throws {
        try service.refreshCachedTile(tile)
    }

    @MainActor
    func expireCachedTiles() throws {
        try service.expireCachedTiles()
    }

    func cachedTileETag(for tile: VectorTile) throws -> String {
        try service.cachedTileETag(for: tile)
    }
}

@MainActor
struct StorageRoutes {
    private let service: any RouteStorageService
    private let reversedRouteFactory: (Route) async throws -> Route?

    init(
        service: any RouteStorageService,
        reversedRouteFactory: @escaping (Route) async throws -> Route?
    ) {
        self.service = service
        self.reversedRouteFactory = reversedRouteFactory
    }

    var backingServiceType: Any.Type {
        type(of: service)
    }

    func routes() async -> [Route] {
        await service.routes()
    }

    func routeIDs(sortedBy sortOrder: StorageListSortOrder, userLocation: SSGeoLocation?) async -> [String] {
        await service.routeIDs(sortedBy: sortOrder, userLocation: userLocation)
    }

    func route(byID id: String) async -> Route? {
        await service.route(byID: id)
    }

    func routeMetadata(byID id: String) async -> RouteReadMetadata? {
        await service.routeMetadata(byID: id)
    }

    func routeParameters(byID id: String, context: RouteParameters.Context) async -> RouteParameters? {
        await service.routeParameters(byID: id, context: context)
    }

    func routeParameters(for route: Route, context: RouteParameters.Context) async -> RouteParameters? {
        await service.routeParameters(for: route, context: context)
    }

    func routeParametersForBackup() async -> [RouteParameters] {
        await service.routeParametersForBackup()
    }

    func firstWaypointCoordinate(for waypoints: [RouteWaypointParameters]) async -> CLLocationCoordinate2D? {
        await service.firstWaypointCoordinate(for: waypoints)
    }

    func containsRoute(id: String) async -> Bool {
        await service.containsRoute(id: id)
    }

    func addRoute(_ request: RoutePersistenceRequest) async throws {
        try await service.addRoute(request)
    }

    func updateRoute(id: String, with request: RoutePersistenceRequest) async throws {
        try await service.updateRoute(id: id, with: request)
    }

    func importRoute(_ route: Route, with request: RoutePersistenceRequest) async throws {
        try await service.importRoute(route, with: request)
    }

    func importRouteFromCloud(_ route: Route) async throws {
        try await service.importRouteFromCloud(route)
    }

    func markRouteSelected(id: String) async throws {
        try await service.markRouteSelected(id: id)
    }

    func deleteRoute(id: String) async throws {
        try await service.deleteRoute(id: id)
    }

    func removeAllRoutes() async throws {
        try await service.removeAllRoutes()
    }

    func createReversedRoute(from route: Route) async throws -> Route? {
        try await reversedRouteFactory(route)
    }
}

@MainActor
struct StorageReferences {
    private let service: any ReferenceStorageService

    init(service: any ReferenceStorageService) {
        self.service = service
    }

    var backingServiceType: Any.Type {
        type(of: service)
    }

    func referenceEntities() async -> [ReferenceEntity] {
        await service.referenceEntities()
    }

    func referenceEntity(byID id: String) async -> ReferenceEntity? {
        await service.referenceEntity(byID: id)
    }

    func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? {
        await service.referenceEntity(byEntityKey: key)
    }

    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? {
        await service.referenceEntity(byCoordinate: coordinate)
    }

    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? {
        await service.referenceEntity(byGenericLocation: location)
    }

    func referenceMetadata(byID id: String) async -> ReferenceReadMetadata? {
        await service.referenceMetadata(byID: id)
    }

    func markerParameters(byID id: String) async -> MarkerParameters? {
        await service.markerParameters(byID: id)
    }

    func markerParameters(for entity: POI) async -> MarkerParameters? {
        await service.markerParameters(for: entity)
    }

    func markerParametersForBackup() async -> [MarkerParameters] {
        await service.markerParametersForBackup()
    }

    func cachedAddressRecords() async -> [AddressCacheRecord] {
        await service.cachedAddressRecords()
    }

    func referenceMetadataExists(id: String) async -> Bool {
        await service.referenceMetadataExists(id: id)
    }

    func routeNames(containingMarkerID markerID: String) async -> [String] {
        await service.routeNames(containingMarkerID: markerID)
    }

    func addReferenceEntity(entityKey: String, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        try await service.addReferenceEntity(
            entityKey: entityKey,
            nickname: nickname,
            estimatedAddress: estimatedAddress,
            annotation: annotation
        )
    }

    func addReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        try await service.addReferenceEntity(
            location: location,
            nickname: nickname,
            estimatedAddress: estimatedAddress,
            annotation: annotation
        )
    }

    func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String {
        try await service.addTemporaryReferenceEntity(entityKey: entityKey, estimatedAddress: estimatedAddress)
    }

    func addTemporaryReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?) async throws -> String {
        try await service.addTemporaryReferenceEntity(
            location: location,
            nickname: nickname,
            estimatedAddress: estimatedAddress
        )
    }

    func updateReferenceEntity(
        id: String,
        location: SSGeoCoordinate?,
        nickname: String?,
        estimatedAddress: String?,
        annotation: String?
    ) async throws {
        try await service.updateReferenceEntity(
            id: id,
            location: location,
            nickname: nickname,
            estimatedAddress: estimatedAddress,
            annotation: annotation
        )
    }

    func importReferenceEntityFromCloud(markerParameters: MarkerParameters, entity: POI) async throws {
        try await service.importReferenceEntityFromCloud(markerParameters: markerParameters, entity: entity)
    }

    func markReferenceEntitySelected(id: String) async throws {
        try await service.markReferenceEntitySelected(id: id)
    }

    func setReferenceEntityTemporary(id: String, temporary: Bool) async throws {
        try await service.setReferenceEntityTemporary(id: id, temporary: temporary)
    }

    func removeReferenceEntity(id: String) async throws {
        try await service.removeReferenceEntity(id: id)
    }

    func removeTemporaryReferenceEntities() async throws {
        try await service.removeTemporaryReferenceEntities()
    }

    func removeAllReferenceEntities() async throws {
        try await service.removeAllReferenceEntities()
    }

    func restoreCachedAddresses(_ addresses: [AddressCacheRecord]) async throws {
        try await service.restoreCachedAddresses(addresses)
    }

    func cleanCorruptReferenceEntities() async throws {
        try await service.cleanCorruptReferenceEntities()
    }

    func clearNewReferenceEntitiesAndRoutes() async throws {
        try await service.clearNewReferenceEntitiesAndRoutes()
    }
}

@MainActor
struct StoragePointsOfInterest {
    private let service: any PointOfInterestStorageService

    init(service: any PointOfInterestStorageService) {
        self.service = service
    }

    var backingServiceType: Any.Type {
        type(of: service)
    }

    func pointOfInterest(byKey key: String) async -> POI? {
        await service.pointOfInterest(byKey: key)
    }

    func recentlySelectedPointsOfInterest() async -> [POI] {
        await service.recentlySelectedPointsOfInterest()
    }

    func estimatedAddress(near location: SSGeoLocation) async -> EstimatedAddressReadData? {
        await service.estimatedAddress(near: location)
    }

    func markPointOfInterestSelected(entityKey: String) async throws {
        try await service.markPointOfInterestSelected(entityKey: entityKey)
    }

    func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
        try await service.materializePointOfInterest(from: location)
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
