// Copyright (c) Soundscape Community Contributers.

import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo

public enum GRDBRouteListSortOrder: Sendable, Equatable {
    case alphanumeric
    case distance
}

public struct GRDBPersistedRouteMutation: Sendable {
    public let updatedRoute: Route
    public let unlinkedReversedRoute: Route?

    public init(updatedRoute: Route, unlinkedReversedRoute: Route?) {
        self.updatedRoute = updatedRoute
        self.unlinkedReversedRoute = unlinkedReversedRoute
    }
}

public enum GRDBCreateReversedRouteResult: Sendable {
    case existing(Route)
    case created(addedReversedRoute: Route, linkedOriginalRoute: Route, linkedReversedRoute: Route)
}

public extension GRDBUserDataStore {
    func routeMetadata(byID id: String) throws -> RouteReadMetadata? {
        try route(byID: id).map {
            RouteReadMetadata(id: $0.id, lastUpdatedDate: $0.lastUpdatedDate)
        }
    }

    func containsRoute(id: String) throws -> Bool {
        try route(byID: id) != nil
    }

    @MainActor
    func routeIDs(
        sortedBy sortOrder: GRDBRouteListSortOrder,
        userLocation: SSGeoLocation?,
        distanceToClosestLocation: (String, SSGeoLocation) async -> Double?
    ) async throws -> [String] {
        let storedRoutes = try routes()

        guard sortOrder == .distance else {
            return storedRoutes.sorted { $0.name < $1.name }.map(\.id)
        }

        let referenceLocation = userLocation ?? SSGeoLocation(
            coordinate: SSGeoCoordinate(latitude: 0.0, longitude: 0.0)
        )
        var routeDistances: [(id: String, distance: Double)] = []
        routeDistances.reserveCapacity(storedRoutes.count)

        for route in storedRoutes {
            guard let start = route.waypoints.ordered.first else {
                routeDistances.append((id: route.id, distance: Double.greatestFiniteMagnitude))
                continue
            }

            let distance = await distanceToClosestLocation(start.markerId, referenceLocation)
                ?? Double.greatestFiniteMagnitude
            routeDistances.append((id: route.id, distance: distance))
        }

        return routeDistances.sorted { $0.distance < $1.distance }.map(\.id)
    }

    @MainActor
    func routeParameters(
        byID id: String,
        context: RouteParameters.Context,
        resolveMarkerParametersByID: (String) async -> MarkerParameters?
    ) async throws -> RouteParameters? {
        guard let storedRoute = try route(byID: id) else {
            return nil
        }

        return await routeParameters(
            for: storedRoute,
            context: context,
            resolveMarkerParametersByID: resolveMarkerParametersByID
        )
    }

    @MainActor
    func routeParameters(
        for route: Route,
        context: RouteParameters.Context,
        resolveMarkerParametersByID: (String) async -> MarkerParameters?
    ) async -> RouteParameters? {
        var waypoints: [RouteWaypointParameters] = []
        waypoints.reserveCapacity(route.waypoints.count)

        for waypoint in route.waypoints {
            let marker = await resolveMarkerParametersByID(waypoint.markerId)
            waypoints.append(
                RouteWaypointParameters(index: waypoint.index, markerId: waypoint.markerId, marker: marker)
            )
        }

        if context != .backup, waypoints.contains(where: { $0.marker == nil }) {
            return nil
        }

        return RouteParameters(
            id: route.id,
            name: route.name,
            routeDescription: route.routeDescription,
            waypoints: waypoints,
            createdDate: context == .backup ? route.createdDate : nil,
            lastUpdatedDate: context == .backup ? route.lastUpdatedDate : nil,
            lastSelectedDate: context == .backup ? route.lastSelectedDate : nil
        )
    }

    @MainActor
    func routeParametersForBackup(
        resolveMarkerParametersByID: (String) async -> MarkerParameters?
    ) async throws -> [RouteParameters] {
        let storedRoutes = try routes()
        var parameters: [RouteParameters] = []
        parameters.reserveCapacity(storedRoutes.count)

        for route in storedRoutes {
            if let routeParameters = await routeParameters(
                for: route,
                context: .backup,
                resolveMarkerParametersByID: resolveMarkerParametersByID
            ) {
                parameters.append(routeParameters)
            }
        }

        return parameters
    }

    func firstWaypointCoordinate(for waypoints: [RouteWaypointParameters]) throws -> SSGeoCoordinate? {
        guard let first = waypoints.min(by: { $0.index < $1.index }) else {
            return nil
        }

        if let coordinate = first.marker?.location.coordinate {
            return SSGeoCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
        }

        return try referenceEntity(byID: first.markerId)?.coordinate
    }

    @MainActor
    func distanceToClosestLocation(
        forMarkerID markerID: String,
        from location: SSGeoLocation,
        resolvePointOfInterestByKey: (String) async -> POI?
    ) async -> Double? {
        guard let reference = try? referenceEntity(byID: markerID) else {
            return nil
        }

        if let entityKey = reference.entityKey,
           let pointOfInterest = await resolvePointOfInterestByKey(entityKey) {
            return pointOfInterest.distanceToClosestLocation(from: location, useEntranceIfAvailable: true)
        }

        return SSGeoMath.distanceMeters(from: location.coordinate, to: reference.coordinate)
    }

    @MainActor
    func prepareRouteForPersistence(
        _ route: Route,
        preferredCoordinate: SSGeoCoordinate? = nil,
        ensureWaypointReferences: Bool,
        resolvePersistedWaypointMarkerID: (RouteWaypoint) async throws -> String?
    ) async throws -> Route {
        var persistedRoute = route

        if ensureWaypointReferences {
            for index in persistedRoute.waypoints.indices {
                guard let markerID = try await resolvePersistedWaypointMarkerID(persistedRoute.waypoints[index]) else {
                    continue
                }

                persistedRoute.waypoints[index].markerId = markerID
            }
        }

        let coordinate = try resolvedFirstWaypointCoordinate(
            for: persistedRoute.waypoints,
            preferredCoordinate: preferredCoordinate
        )
        persistedRoute.firstWaypointLatitude = coordinate?.latitude
        persistedRoute.firstWaypointLongitude = coordinate?.longitude
        return persistedRoute
    }

    func resolvedFirstWaypointCoordinate(
        for waypoints: [RouteWaypoint],
        preferredCoordinate: SSGeoCoordinate? = nil
    ) throws -> SSGeoCoordinate? {
        if let preferredCoordinate {
            return preferredCoordinate
        }

        guard let first = waypoints.ordered.first else {
            return nil
        }

        if let reference = try referenceEntity(byID: first.markerId) {
            return reference.coordinate
        }

        return first.importedReferenceEntity?.coordinate
    }

    func removeWaypointFromAllRoutes(markerId: String) throws -> [GRDBPersistedRouteMutation] {
        let storedRoutes = try routes(containingMarkerID: markerId)
        var mutations: [GRDBPersistedRouteMutation] = []
        mutations.reserveCapacity(storedRoutes.count)

        for route in storedRoutes {
            guard let index = route.waypoints.firstIndex(where: { $0.markerId == markerId }) else {
                continue
            }

            var updatedRoute = route
            let waypointIndex = updatedRoute.waypoints[index].index
            updatedRoute.waypoints.remove(at: index)
            for position in updatedRoute.waypoints.indices where updatedRoute.waypoints[position].index > waypointIndex {
                updatedRoute.waypoints[position].index -= 1
            }

            updatedRoute.lastUpdatedDate = Date()
            let resolvedCoordinate = try resolvedFirstWaypointCoordinate(for: updatedRoute.waypoints)
            updatedRoute.firstWaypointLatitude = resolvedCoordinate?.latitude
            updatedRoute.firstWaypointLongitude = resolvedCoordinate?.longitude

            let mutation = try unlinkReversedRouteIfNeeded(existing: route, updated: updatedRoute)
            try persistRoute(mutation.updatedRoute)
            mutations.append(mutation)
        }

        return mutations
    }

    func updateWaypointInAllRoutes(markerId: String) throws -> [GRDBPersistedRouteMutation] {
        let storedRoutes = try routes(containingMarkerID: markerId)
        var mutations: [GRDBPersistedRouteMutation] = []

        for route in storedRoutes where route.waypoints.ordered.first?.markerId == markerId {
            var updatedRoute = route
            updatedRoute.lastUpdatedDate = Date()
            let resolvedCoordinate = try resolvedFirstWaypointCoordinate(for: updatedRoute.waypoints)
            updatedRoute.firstWaypointLatitude = resolvedCoordinate?.latitude
            updatedRoute.firstWaypointLongitude = resolvedCoordinate?.longitude
            try persistRoute(updatedRoute)
            mutations.append(GRDBPersistedRouteMutation(updatedRoute: updatedRoute, unlinkedReversedRoute: nil))
        }

        return mutations
    }

    func unlinkReversedRouteIfNeeded(existing: Route?, updated: Route) throws -> GRDBPersistedRouteMutation {
        guard let existing else {
            return GRDBPersistedRouteMutation(updatedRoute: updated, unlinkedReversedRoute: nil)
        }

        let existingWaypointIDs = existing.waypoints.ordered.map(\.markerId)
        let updatedWaypointIDs = updated.waypoints.ordered.map(\.markerId)
        guard existing.reversedRouteId != nil, existingWaypointIDs != updatedWaypointIDs else {
            return GRDBPersistedRouteMutation(updatedRoute: updated, unlinkedReversedRoute: nil)
        }

        var unlinkedReversedRoute: Route?
        if let reversedRouteID = existing.reversedRouteId,
           var reversedRoute = try route(byID: reversedRouteID) {
            reversedRoute.reversedRouteId = nil
            reversedRoute.lastUpdatedDate = Date()
            try persistRoute(reversedRoute)
            unlinkedReversedRoute = reversedRoute
        }

        var unlinkedRoute = updated
        unlinkedRoute.reversedRouteId = nil
        return GRDBPersistedRouteMutation(updatedRoute: unlinkedRoute, unlinkedReversedRoute: unlinkedReversedRoute)
    }

    func createReversedRoute(from route: Route, baseName: String) throws -> GRDBCreateReversedRouteResult? {
        if let reversedId = route.reversedRouteId,
           let existing = try self.route(byID: reversedId) {
            return .existing(existing)
        }

        guard !route.waypoints.isEmpty else {
            return nil
        }

        let reversedWaypoints = route.waypoints.ordered.reversed().enumerated().map { index, waypoint -> RouteWaypoint in
            var reversed = waypoint
            reversed.index = index
            return reversed
        }

        let firstWaypointCoordinate = try resolvedFirstWaypointCoordinate(for: reversedWaypoints)
        var reversedRoute = Route(
            name: baseName,
            routeDescription: route.routeDescription,
            waypoints: reversedWaypoints,
            firstWaypointLatitude: firstWaypointCoordinate?.latitude,
            firstWaypointLongitude: firstWaypointCoordinate?.longitude
        )

        let existingRoutes = try routes()
        var finalName = baseName
        var suffix = 2
        while let existing = existingRoutes.first(where: { $0.name == finalName }) {
            let existingIDs = existing.waypoints.ordered.map(\.markerId)
            let reversedIDs = reversedRoute.waypoints.ordered.map(\.markerId)
            if existingIDs == reversedIDs {
                return .existing(existing)
            }

            finalName = "\(baseName) (\(suffix))"
            suffix += 1
        }

        reversedRoute.name = finalName
        try persistRoute(reversedRoute)
        let addedReversedRoute = reversedRoute

        var original = route
        original.reversedRouteId = reversedRoute.id
        reversedRoute.reversedRouteId = original.id
        original.lastUpdatedDate = Date()
        reversedRoute.lastUpdatedDate = original.lastUpdatedDate

        try persistRoute(original)
        try persistRoute(reversedRoute)

        return .created(
            addedReversedRoute: addedReversedRoute,
            linkedOriginalRoute: original,
            linkedReversedRoute: reversedRoute
        )
    }
}
