// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataContracts
import SSGeo
import SSDataDomain

public enum StorageListSortOrder: Sendable {
    case alphanumeric
    case distance
}

public struct SpatialDataTileSnapshot {
    public let tile: VectorTile
    public let pointsOfInterest: [POI]
    public let intersections: [Intersection]
    public let roads: [Road]

    public init(tile: VectorTile, pointsOfInterest: [POI], intersections: [Intersection], roads: [Road]) {
        self.tile = tile
        self.pointsOfInterest = pointsOfInterest
        self.intersections = intersections
        self.roads = roads
    }
}

public enum SpatialCacheTileFetchStatus: Sendable {
    case missing
    case stale
    case current
}

@MainActor
public protocol SpatialGraphReadService {
    func pointOfInterest(byKey key: String?) async -> POI?
    func road(byKey key: String) async -> Road?
    func roadType(forKey key: String) async -> String?
    func roadIsRoundabout(forKey key: String) async -> Bool
    func intersections(forRoadKey key: String) async -> [Intersection]
    func roads(forIntersectionKey key: String) async -> [Road]
    func roadCoordinates(forKey key: String) async -> [CLLocationCoordinate2D]?
    func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) async -> [ReferenceEntity]
    func tileSnapshots(around location: CLLocation, radius: CLLocationDistance, zoomLevel: UInt) async -> [SpatialDataTileSnapshot]
    func genericLocations(near location: CLLocation, range: CLLocationDistance?) async -> [POI]
}

public protocol SpatialCacheMaintenanceService {
    @MainActor
    func clearCacheFiles() -> Bool

    @MainActor
    func tileFetchStatus(for tile: VectorTile) throws -> SpatialCacheTileFetchStatus

    @MainActor
    func storeFetchedTile(
        _ tile: VectorTile,
        parsedData json: [String: Any],
        etag: String,
        superCategories: SuperCategories
    ) throws

    @MainActor
    func trackedTiles(at zoomLevel: UInt, destinationCoordinate: CLLocationCoordinate2D?) -> Set<VectorTile>

    @MainActor
    func refreshCachedTile(_ tile: VectorTile) throws

    @MainActor
    func expireCachedTiles() throws

    func cachedTileETag(for tile: VectorTile) throws -> String
}

@MainActor
public struct ContractBackedSpatialGraphReadService: SpatialGraphReadService {
    private let spatialRead: any SpatialReadContract

    public init(spatialRead: any SpatialReadContract) {
        self.spatialRead = spatialRead
    }

    public init(spatialData: any SpatialDataContract) {
        self.init(spatialRead: spatialData)
    }

    public func pointOfInterest(byKey key: String?) async -> POI? {
        guard let key else {
            return nil
        }

        return await spatialRead.poi(byKey: key)
    }

    public func road(byKey key: String) async -> Road? {
        await spatialRead.road(byKey: key)
    }

    public func roadType(forKey key: String) async -> String? {
        await spatialRead.roadType(forKey: key)
    }

    public func roadIsRoundabout(forKey key: String) async -> Bool {
        await spatialRead.roadIsRoundabout(forKey: key)
    }

    public func intersections(forRoadKey key: String) async -> [Intersection] {
        await spatialRead.intersections(forRoadKey: key)
    }

    public func roads(forIntersectionKey key: String) async -> [Road] {
        await spatialRead.roads(forIntersectionKey: key)
    }

    public func roadCoordinates(forKey key: String) async -> [CLLocationCoordinate2D]? {
        await spatialRead.roadCoordinates(forKey: key)?.map(\.clCoordinate)
    }

    public func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) async -> [ReferenceEntity] {
        await spatialRead.referenceEntities(near: coordinate.ssGeoCoordinate, rangeMeters: range)
    }

    public func tileSnapshots(around location: CLLocation,
                              radius: CLLocationDistance,
                              zoomLevel: UInt) async -> [SpatialDataTileSnapshot] {
        await spatialRead.tileSnapshots(around: location.ssGeoLocation, radiusMeters: radius, zoomLevel: zoomLevel)
    }

    public func genericLocations(near location: CLLocation, range: CLLocationDistance?) async -> [POI] {
        await spatialRead.genericLocations(near: location.ssGeoLocation, rangeMeters: range)
    }
}

public struct RoutePersistenceRequest: Sendable {
    public let name: String
    public let routeDescription: String?
    public let waypoints: [RouteWaypoint]
    public let firstWaypointCoordinate: SSGeoCoordinate?

    public init(
        name: String,
        routeDescription: String?,
        waypoints: [RouteWaypoint],
        firstWaypointCoordinate: SSGeoCoordinate?
    ) {
        self.name = name
        self.routeDescription = routeDescription
        self.waypoints = waypoints
        self.firstWaypointCoordinate = firstWaypointCoordinate
    }

    package var resolvedFirstWaypointCoordinate: SSGeoCoordinate? {
        firstWaypointCoordinate ?? waypoints.ordered.first?.importedReferenceEntity?.coordinate
    }

    package func makeRoute(id: String? = nil) -> Route {
        var route = Route(
            name: name,
            description: routeDescription,
            waypoints: waypoints,
            firstWaypointCoordinate: resolvedFirstWaypointCoordinate?.clCoordinate
        )
        if let id {
            route.id = id
        }
        return route
    }

    package func applied(to route: Route) -> Route {
        var updatedRoute = route

        if updatedRoute.name != name {
            updatedRoute.name = name
        }

        if updatedRoute.routeDescription != routeDescription {
            updatedRoute.routeDescription = routeDescription
        }

        let existingMarkerIDs = updatedRoute.waypoints.ordered.map(\.markerId)
        let updatedMarkerIDs = waypoints.ordered.map(\.markerId)
        if existingMarkerIDs != updatedMarkerIDs {
            updatedRoute.waypoints = waypoints
            updatedRoute.firstWaypointLatitude = resolvedFirstWaypointCoordinate?.latitude
            updatedRoute.firstWaypointLongitude = resolvedFirstWaypointCoordinate?.longitude
        }

        return updatedRoute
    }
}

@MainActor
public protocol RouteStorageService {
    func routes() async -> [Route]
    func routeIDs(sortedBy sortOrder: StorageListSortOrder, userLocation: SSGeoLocation?) async -> [String]
    func route(byID id: String) async -> Route?
    func routeMetadata(byID id: String) async -> RouteReadMetadata?
    func routeParameters(byID id: String, context: RouteParameters.Context) async -> RouteParameters?
    func routeParameters(for route: Route, context: RouteParameters.Context) async -> RouteParameters?
    func routeParametersForBackup() async -> [RouteParameters]
    func firstWaypointCoordinate(for waypoints: [RouteWaypointParameters]) async -> CLLocationCoordinate2D?
    func containsRoute(id: String) async -> Bool
    func addRoute(_ request: RoutePersistenceRequest) async throws
    func updateRoute(id: String, with request: RoutePersistenceRequest) async throws
    func importRoute(_ route: Route, with request: RoutePersistenceRequest) async throws
    func importRouteFromCloud(_ route: Route) async throws
    func markRouteSelected(id: String) async throws
    func deleteRoute(id: String) async throws
    func removeAllRoutes() async throws
}

@MainActor
public struct ContractBackedRouteStorageService: RouteStorageService {
    private let spatialRead: any SpatialReadContract
    private let spatialWrite: any SpatialWriteContract
    private let spatialMaintenanceWrite: any SpatialMaintenanceWriteContract

    public init(
        spatialRead: any SpatialReadContract,
        spatialWrite: any SpatialWriteContract,
        spatialMaintenanceWrite: any SpatialMaintenanceWriteContract
    ) {
        self.spatialRead = spatialRead
        self.spatialWrite = spatialWrite
        self.spatialMaintenanceWrite = spatialMaintenanceWrite
    }

    public init(spatialData: any SpatialDataContract) {
        self.init(spatialRead: spatialData,
                  spatialWrite: spatialData,
                  spatialMaintenanceWrite: spatialData)
    }

    public func routes() async -> [Route] {
        await spatialRead.routes()
    }

    public func routeIDs(sortedBy sortOrder: StorageListSortOrder, userLocation: SSGeoLocation?) async -> [String] {
        let routes = await routes()

        guard sortOrder == .distance else {
            return routes
                .sorted { $0.name < $1.name }
                .map(\.id)
        }

        let referenceLocation = userLocation ?? SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 0.0, longitude: 0.0))
        let routeDistances: [(id: String, distance: Double)] = await withTaskGroup(of: (id: String, distance: Double).self) { group in
            for route in routes {
                group.addTask {
                    guard let start = route.waypoints.ordered.first else {
                        return (id: route.id, distance: Double.greatestFiniteMagnitude)
                    }

                    let distance = await spatialRead.distanceToClosestLocation(forMarkerID: start.markerId,
                                                                               from: referenceLocation)
                        ?? Double.greatestFiniteMagnitude

                    return (id: route.id, distance: distance)
                }
            }

            return await group.reduce(into: []) { results, routeDistance in
                results.append(routeDistance)
            }
        }

        return routeDistances
            .sorted { $0.distance < $1.distance }
            .map(\.id)
    }

    public func route(byID id: String) async -> Route? {
        await spatialRead.route(byKey: id)
    }

    public func routeMetadata(byID id: String) async -> RouteReadMetadata? {
        await spatialRead.routeMetadata(byKey: id)
    }

    public func routeParameters(byID id: String, context: RouteParameters.Context) async -> RouteParameters? {
        await spatialRead.routeParameters(byKey: id, context: context)
    }

    public func routeParameters(for route: Route, context: RouteParameters.Context) async -> RouteParameters? {
        await RouteParameters(route: route, context: context, using: spatialRead)
    }

    public func routeParametersForBackup() async -> [RouteParameters] {
        await spatialRead.routeParametersForBackup()
    }

    public func firstWaypointCoordinate(for waypoints: [RouteWaypointParameters]) async -> CLLocationCoordinate2D? {
        guard let first = waypoints.min(by: { $0.index < $1.index }) else {
            return nil
        }

        if let coordinate = first.marker?.location.coordinate {
            return CLLocationCoordinate2D(latitude: coordinate.latitude,
                                          longitude: coordinate.longitude)
        }

        guard let marker = await spatialRead.referenceEntity(byID: first.markerId) else {
            return nil
        }

        return marker.coordinate.clCoordinate
    }

    public func containsRoute(id: String) async -> Bool {
        await route(byID: id) != nil
    }

    public func addRoute(_ request: RoutePersistenceRequest) async throws {
        try await spatialWrite.addRoute(request.makeRoute())
    }

    public func updateRoute(id: String, with request: RoutePersistenceRequest) async throws {
        try await spatialWrite.updateRoute(request.makeRoute(id: id))
    }

    public func importRoute(_ route: Route, with request: RoutePersistenceRequest) async throws {
        try await spatialWrite.addRoute(request.applied(to: route))
    }

    public func importRouteFromCloud(_ route: Route) async throws {
        try await spatialMaintenanceWrite.importRouteFromCloud(route)
    }

    public func markRouteSelected(id: String) async throws {
        try await spatialWrite.markRouteSelected(id: id)
    }

    public func deleteRoute(id: String) async throws {
        try await spatialWrite.deleteRoute(id: id)
    }

    public func removeAllRoutes() async throws {
        try await spatialMaintenanceWrite.removeAllRoutes()
    }
}

@MainActor
public protocol ReferenceStorageService {
    func referenceEntities() async -> [ReferenceEntity]
    func referenceEntity(byID id: String) async -> ReferenceEntity?
    func referenceEntity(byEntityKey key: String) async -> ReferenceEntity?
    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity?
    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity?
    func referenceMetadata(byID id: String) async -> ReferenceReadMetadata?
    func markerParameters(byID id: String) async -> MarkerParameters?
    func markerParameters(for entity: POI) async -> MarkerParameters?
    func markerParametersForBackup() async -> [MarkerParameters]
    func cachedAddressRecords() async -> [AddressCacheRecord]
    func referenceMetadataExists(id: String) async -> Bool
    func routeNames(containingMarkerID markerID: String) async -> [String]
    func addReferenceEntity(entityKey: String, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String
    func addReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String
    func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String
    func addTemporaryReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?) async throws -> String
    func updateReferenceEntity(id: String, location: SSGeoCoordinate?, nickname: String?, estimatedAddress: String?, annotation: String?) async throws
    func importReferenceEntityFromCloud(markerParameters: MarkerParameters, entity: POI) async throws
    func markReferenceEntitySelected(id: String) async throws
    func setReferenceEntityTemporary(id: String, temporary: Bool) async throws
    func removeReferenceEntity(id: String) async throws
    func removeTemporaryReferenceEntities() async throws
    func removeAllReferenceEntities() async throws
    func restoreCachedAddresses(_ addresses: [AddressCacheRecord]) async throws
    func cleanCorruptReferenceEntities() async throws
    func clearNewReferenceEntitiesAndRoutes() async throws
}

@MainActor
public struct ContractBackedReferenceStorageService: ReferenceStorageService {
    private let spatialRead: any SpatialReadContract
    private let spatialWrite: any SpatialWriteContract
    private let spatialMaintenanceWrite: any SpatialMaintenanceWriteContract
    private let cachedAddressRecordsResolver: () async -> [AddressCacheRecord]
    private let restoreCachedAddressesWriter: ([AddressCacheRecord]) async throws -> Void

    public init(
        spatialRead: any SpatialReadContract,
        spatialWrite: any SpatialWriteContract,
        spatialMaintenanceWrite: any SpatialMaintenanceWriteContract,
        cachedAddressRecords: @escaping () async -> [AddressCacheRecord],
        restoreCachedAddresses: @escaping ([AddressCacheRecord]) async throws -> Void
    ) {
        self.spatialRead = spatialRead
        self.spatialWrite = spatialWrite
        self.spatialMaintenanceWrite = spatialMaintenanceWrite
        self.cachedAddressRecordsResolver = cachedAddressRecords
        self.restoreCachedAddressesWriter = restoreCachedAddresses
    }

    public func referenceEntities() async -> [ReferenceEntity] {
        await spatialRead.referenceEntities()
    }

    public func referenceEntity(byID id: String) async -> ReferenceEntity? {
        await spatialRead.referenceEntity(byID: id)
    }

    public func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? {
        await spatialRead.referenceEntity(byEntityKey: key)
    }

    public func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? {
        await spatialRead.referenceEntity(byCoordinate: coordinate)
    }

    public func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? {
        await spatialRead.referenceEntity(byGenericLocation: location)
    }

    public func referenceMetadata(byID id: String) async -> ReferenceReadMetadata? {
        await spatialRead.referenceMetadata(byID: id)
    }

    public func markerParameters(byID id: String) async -> MarkerParameters? {
        await spatialRead.markerParameters(byID: id)
    }

    public func markerParameters(for entity: POI) async -> MarkerParameters? {
        if let location = entity as? GenericLocation {
            return await spatialRead.markerParameters(byCoordinate: location.geoCoordinate)
        }

        return await spatialRead.markerParameters(byEntityKey: entity.key)
    }

    public func markerParametersForBackup() async -> [MarkerParameters] {
        await spatialRead.markerParametersForBackup()
    }

    public func cachedAddressRecords() async -> [AddressCacheRecord] {
        await cachedAddressRecordsResolver()
    }

    public func referenceMetadataExists(id: String) async -> Bool {
        await spatialRead.referenceMetadata(byID: id) != nil
    }

    public func routeNames(containingMarkerID markerID: String) async -> [String] {
        await spatialRead.routes(containingMarkerID: markerID).map(\.name)
    }

    public func addReferenceEntity(entityKey: String,
                                   nickname: String?,
                                   estimatedAddress: String?,
                                   annotation: String?) async throws -> String {
        try await spatialWrite.addReferenceEntity(entityKey: entityKey,
                                                  nickname: nickname,
                                                  estimatedAddress: estimatedAddress,
                                                  annotation: annotation)
    }

    public func addReferenceEntity(location: GenericLocation,
                                   nickname: String?,
                                   estimatedAddress: String?,
                                   annotation: String?) async throws -> String {
        try await spatialWrite.addReferenceEntity(location: location,
                                                  nickname: nickname,
                                                  estimatedAddress: estimatedAddress,
                                                  annotation: annotation)
    }

    public func addTemporaryReferenceEntity(entityKey: String,
                                            estimatedAddress: String?) async throws -> String {
        try await spatialWrite.addTemporaryReferenceEntity(entityKey: entityKey,
                                                           estimatedAddress: estimatedAddress)
    }

    public func addTemporaryReferenceEntity(location: GenericLocation,
                                            nickname: String?,
                                            estimatedAddress: String?) async throws -> String {
        try await spatialWrite.addTemporaryReferenceEntity(location: location,
                                                           nickname: nickname,
                                                           estimatedAddress: estimatedAddress)
    }

    public func updateReferenceEntity(id: String,
                                      location: SSGeoCoordinate?,
                                      nickname: String?,
                                      estimatedAddress: String?,
                                      annotation: String?) async throws {
        try await spatialWrite.updateReferenceEntity(id: id,
                                                     location: location,
                                                     nickname: nickname,
                                                     estimatedAddress: estimatedAddress,
                                                     annotation: annotation)
    }

    public func importReferenceEntityFromCloud(markerParameters: MarkerParameters,
                                               entity: POI) async throws {
        try await spatialMaintenanceWrite.importReferenceEntityFromCloud(markerParameters: markerParameters,
                                                                        entity: entity)
    }

    public func markReferenceEntitySelected(id: String) async throws {
        try await spatialWrite.markReferenceEntitySelected(id: id)
    }

    public func setReferenceEntityTemporary(id: String, temporary: Bool) async throws {
        try await spatialWrite.setReferenceEntityTemporary(id: id, temporary: temporary)
    }

    public func removeReferenceEntity(id: String) async throws {
        try await spatialWrite.removeReferenceEntity(id: id)
    }

    public func removeTemporaryReferenceEntities() async throws {
        try await spatialMaintenanceWrite.removeTemporaryReferenceEntities()
    }

    public func removeAllReferenceEntities() async throws {
        try await spatialMaintenanceWrite.removeAllReferenceEntities()
    }

    public func restoreCachedAddresses(_ addresses: [AddressCacheRecord]) async throws {
        try await restoreCachedAddressesWriter(addresses)
    }

    public func cleanCorruptReferenceEntities() async throws {
        try await spatialMaintenanceWrite.cleanCorruptReferenceEntities()
    }

    public func clearNewReferenceEntitiesAndRoutes() async throws {
        try await spatialMaintenanceWrite.clearNewReferenceEntitiesAndRoutes()
    }
}

@MainActor
public protocol PointOfInterestStorageService {
    func pointOfInterest(byKey key: String) async -> POI?
    func recentlySelectedPointsOfInterest() async -> [POI]
    func estimatedAddress(near location: SSGeoLocation) async -> EstimatedAddressReadData?
    func markPointOfInterestSelected(entityKey: String) async throws
    func materializePointOfInterest(from location: LocationParameters) async throws -> POI
}

@MainActor
public struct ContractBackedPointOfInterestStorageService: PointOfInterestStorageService {
    private let spatialRead: any SpatialReadContract
    private let spatialWrite: any SpatialWriteContract
    private let estimatedAddressResolver: (SSGeoLocation) async -> EstimatedAddressReadData?
    private let materializePointOfInterestResolver: (LocationParameters) async throws -> POI

    public init(
        spatialRead: any SpatialReadContract,
        spatialWrite: any SpatialWriteContract,
        estimatedAddressResolver: @escaping (SSGeoLocation) async -> EstimatedAddressReadData?,
        materializePointOfInterest: @escaping (LocationParameters) async throws -> POI
    ) {
        self.spatialRead = spatialRead
        self.spatialWrite = spatialWrite
        self.estimatedAddressResolver = estimatedAddressResolver
        self.materializePointOfInterestResolver = materializePointOfInterest
    }

    public func pointOfInterest(byKey key: String) async -> POI? {
        await spatialRead.poi(byKey: key)
    }

    public func recentlySelectedPointsOfInterest() async -> [POI] {
        await spatialRead.recentlySelectedPOIs()
    }

    public func estimatedAddress(near location: SSGeoLocation) async -> EstimatedAddressReadData? {
        await estimatedAddressResolver(location)
    }

    public func markPointOfInterestSelected(entityKey: String) async throws {
        try await spatialWrite.markPointOfInterestSelected(entityKey: entityKey)
    }

    public func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
        try await materializePointOfInterestResolver(location)
    }
}
