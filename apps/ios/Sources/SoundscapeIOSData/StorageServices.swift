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
