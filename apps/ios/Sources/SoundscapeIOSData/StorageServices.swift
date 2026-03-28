// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo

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
public protocol PointOfInterestStorageService {
    func pointOfInterest(byKey key: String) async -> POI?
    func recentlySelectedPointsOfInterest() async -> [POI]
    func estimatedAddress(near location: SSGeoLocation) async -> EstimatedAddressReadData?
    func markPointOfInterestSelected(entityKey: String) async throws
    func materializePointOfInterest(from location: LocationParameters) async throws -> POI
}
