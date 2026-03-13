//
//  Route.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import CoreLocation
import SSDataDomain
import SoundscapeIOSData
import SoundscapeIOSRealm

typealias Route = SSDataDomain.Route

@MainActor
extension Route {
    private static func resolvedFirstWaypointCoordinate(for waypoints: [RouteWaypoint]) -> CLLocationCoordinate2D? {
        guard let first = waypoints.ordered.first else {
            return nil
        }

        if let markerCoordinate = SpatialDataCacheRuntime.referenceEntityCoordinate(byID: first.markerId) {
            return markerCoordinate
        }

        return first.importedReferenceEntity?.coordinate.clCoordinate
    }

    private static func resolvedFirstWaypointCoordinate(for waypoints: [RouteWaypoint],
                                                        using spatialRead: any ReferenceReadContract) async -> CLLocationCoordinate2D? {
        guard let first = waypoints.ordered.first else {
            return nil
        }

        guard let marker = await spatialRead.referenceEntity(byID: first.markerId) else {
            return first.importedReferenceEntity?.coordinate.clCoordinate
        }

        return CLLocationCoordinate2D(latitude: marker.latitude,
                                      longitude: marker.longitude)
    }

    private static func appHasEqualWaypoints(_ lhs: Route, _ rhs: Route) -> Bool {
        lhs.waypoints.ordered.map(\.markerId) == rhs.waypoints.ordered.map(\.markerId)
    }

    private static func appResolvedReversedRouteName(for reversedRoute: Route, among existingRoutes: [Route]) -> (name: String, existingRoute: Route?) {
        var finalName = reversedRoute.name
        var index = 2

        while let existing = existingRoutes.first(where: { $0.name == finalName }) {
            if appHasEqualWaypoints(existing, reversedRoute) {
                return (name: finalName, existingRoute: existing)
            }

            finalName = "\(reversedRoute.name) (\(index))"
            index += 1
        }

        return (name: finalName, existingRoute: nil)
    }

    static func appReversedRoute(from route: Route, using spatialRead: any ReferenceReadContract) async -> Route? {
        guard !route.waypoints.isEmpty else {
            return nil
        }

        let reversedWaypoints = route.waypoints.ordered.reversed().enumerated().map { index, waypoint -> RouteWaypoint in
            var reversed = waypoint
            reversed.index = index
            return reversed
        }

        let firstWaypointCoordinate = await resolvedFirstWaypointCoordinate(for: reversedWaypoints, using: spatialRead)
        let newName = GDLocalizedString("routes.reverse_name_format", route.name)
        return Route(name: newName,
                     description: route.routeDescription,
                     waypoints: reversedWaypoints,
                     firstWaypointCoordinate: firstWaypointCoordinate)
    }

    static func appCreatedReversedRoute(from route: Route,
                                        using spatialRead: any ReferenceReadContract,
                                        existingRoutes: [Route]) async -> (route: Route, existingRoute: Route?)? {
        guard var reversed = await appReversedRoute(from: route, using: spatialRead) else {
            return nil
        }

        let resolution = appResolvedReversedRouteName(for: reversed, among: existingRoutes)
        reversed.name = resolution.name
        return (route: reversed, existingRoute: resolution.existingRoute)
    }

    static func createReversedRoute(from route: Route, using spatialData: any SpatialDataContract) async throws -> Route? {
        if let reversedId = route.reversedRouteId,
           let existing = await spatialData.route(byKey: reversedId) {
            return existing
        }

        let existingRoutes = await spatialData.routes()
        guard let result = await appCreatedReversedRoute(from: route, using: spatialData, existingRoutes: existingRoutes) else {
            return nil
        }

        if let existing = result.existingRoute {
            return existing
        }

        var original = route
        var reversed = result.route

        try await spatialData.addRoute(reversed)

        original.reversedRouteId = reversed.id
        reversed.reversedRouteId = original.id

        try await spatialData.updateRoute(original)
        try await spatialData.updateRoute(reversed)

        return await spatialData.route(byKey: reversed.id) ?? reversed
    }

    var isActive: Bool {
        guard let routeGuidance = AppContext.shared.eventProcessor.activeBehavior as? RouteGuidance else {
            return false
        }

        guard case let .database(activeID) = routeGuidance.content.source else {
            return false
        }

        return activeID == id
    }

    var firstWaypointLocation: CLLocation? {
        guard let latitude = firstWaypointLatitude, let longitude = firstWaypointLongitude else {
            return nil
        }

        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)

        guard coordinate.isValidLocationCoordinate else {
            return nil
        }

        return CLLocation(coordinate)
    }

    @MainActor
    static func firstWaypointCoordinate(for waypoints: [RouteWaypointParameters], using spatialRead: any ReferenceReadContract) async -> CLLocationCoordinate2D? {
        guard let first = waypoints.min(by: { $0.index < $1.index }) else {
            return nil
        }

        if let markerCoordinate = first.marker?.location.coordinate {
            return CLLocationCoordinate2D(latitude: markerCoordinate.latitude,
                                          longitude: markerCoordinate.longitude)
        }

        guard let marker = await spatialRead.referenceEntity(byID: first.markerId) else {
            return nil
        }

        return CLLocationCoordinate2D(latitude: marker.latitude,
                                      longitude: marker.longitude)
    }

    static func asyncObjectKeys(sortedBy: SortStyle, using spatialRead: any SpatialReadContract) async -> [String] {
        if sortedBy == .distance {
            return await distanceSortedRouteIDs(using: spatialRead)
        }

        return await spatialRead.routes()
            .sorted { $0.name < $1.name }
            .map(\.id)
    }

    private static func distanceSortedRouteIDs(using spatialRead: any SpatialReadContract) async -> [String] {
        let userLocation = AppContext.shared.geolocationManager.location ?? CLLocation(latitude: 0.0, longitude: 0.0)
        let routes = await spatialRead.routes()

        let routeDistances: [(id: String, distance: CLLocationDistance)] = await withTaskGroup(of: (id: String, distance: CLLocationDistance).self) { group in
            for route in routes {
                group.addTask {
                    guard let start = route.waypoints.ordered.first else {
                        return (id: route.id, distance: CLLocationDistance.greatestFiniteMagnitude)
                    }

                    let distance = await spatialRead.distanceToClosestLocation(forMarkerID: start.markerId,
                                                                               from: userLocation.ssGeoLocation)
                        ?? CLLocationDistance.greatestFiniteMagnitude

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

    /**
     * Initializes a route for which all associated markers have been added to the Realm database
     *
     * - Parameters:
     *     - name: Name of the route, required
     *     - description: Description of the route, optional
     *     - waypoints: Array of waypoints - All waypoints are markers that exist in the Realm database
     */
    init(name: String, description: String?, waypoints: [RouteWaypoint]) {
        self.init(name: name,
                  description: description,
                  waypoints: waypoints,
                  firstWaypointCoordinate: nil)
    }

    init(name: String, description: String?, waypoints: [RouteWaypoint], firstWaypointCoordinate: CLLocationCoordinate2D?) {
        self.init(name: name,
                  routeDescription: description,
                  waypoints: waypoints)

        if let resolvedFirstWaypointCoordinate = firstWaypointCoordinate
            ?? Self.resolvedFirstWaypointCoordinate(for: waypoints) {
            firstWaypointLatitude = resolvedFirstWaypointCoordinate.latitude
            firstWaypointLongitude = resolvedFirstWaypointCoordinate.longitude
        }
    }

    /**
     Only use this initializer when you made sure all the route waypoints (marker)
     were already imported to the database.
     */
    init(from parameters: RouteParameters) {
        self.init(from: parameters, firstWaypointCoordinate: nil)
    }

    init(from parameters: RouteParameters, firstWaypointCoordinate: CLLocationCoordinate2D?) {
        let parameterWaypoints = parameters.waypoints.map { RouteWaypoint(from: $0) }
        let resolvedFirstWaypointCoordinate = firstWaypointCoordinate
            ?? Self.resolvedFirstWaypointCoordinate(for: parameterWaypoints)

        self.init(id: parameters.id,
                  name: parameters.name,
                  routeDescription: parameters.routeDescription,
                  waypoints: parameterWaypoints,
                  firstWaypointLatitude: resolvedFirstWaypointCoordinate?.latitude,
                  firstWaypointLongitude: resolvedFirstWaypointCoordinate?.longitude,
                  isNew: true,
                  createdDate: parameters.createdDate ?? Date(),
                  lastUpdatedDate: parameters.lastUpdatedDate ?? Date(),
                  lastSelectedDate: parameters.lastSelectedDate ?? Date(),
                  reversedRouteId: nil)
    }
}
