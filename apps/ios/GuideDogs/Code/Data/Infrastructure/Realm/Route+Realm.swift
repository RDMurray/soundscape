//
//  Route+Realm.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import RealmSwift
import CoreLocation
import SSDataContracts
import SSDataDomain
import SoundscapeIOSData

@MainActor
extension Route {
    private static func realmRoute(forPrimaryKey key: String) -> Route? {
        autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                return nil
            }

            return database.object(ofType: RealmRoute.self, forPrimaryKey: key)?.domainModel
        }
    }

    private static func directUserDataStore() -> GRDBUserDataStore? {
        do {
            return try GRDBUserDataStore()
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to open GRDB user-data store for transitional route sync: \(error)")
            return nil
        }
    }

    private static func requireDirectUserDataStore(logContext: String) throws -> GRDBUserDataStore {
        guard let store = directUserDataStore() else {
            RealmBackendSupportRuntime.logAppError("Unable to open GRDB user-data store for \(logContext)")
            throw RouteDataError.databaseError
        }

        return store
    }

    private static func syncRoutesToDirectUserStore(routeIDs: [String], deletedRouteIDs: [String] = []) {
        guard let store = directUserDataStore() else {
            return
        }

        for routeID in Set(routeIDs) {
            guard let route = realmRoute(forPrimaryKey: routeID) else {
                continue
            }

            do {
                try store.persistRoute(route)
            } catch {
                RealmBackendSupportRuntime.logAppError("Unable to mirror route \(routeID) into GRDB: \(error)")
            }
        }

        for routeID in Set(deletedRouteIDs) {
            do {
                _ = try store.deleteRoute(id: routeID)
            } catch {
                RealmBackendSupportRuntime.logAppError("Unable to remove deleted route \(routeID) from GRDB: \(error)")
            }
        }
    }

    private static func resolvedFirstWaypointCoordinate(for route: Route, preferredCoordinate: CLLocationCoordinate2D?) -> CLLocationCoordinate2D? {
        if let preferredCoordinate {
            return preferredCoordinate
        }

        if let routeCoordinate = route.firstWaypointLocation?.coordinate {
            return routeCoordinate
        }

        return firstWaypointCoordinate(for: route.waypoints)
    }

    private static func resolvedReversedRouteName(for reversedRoute: Route) -> (name: String, existingRoute: Route?) {
        var finalName = reversedRoute.name
        var index = 2

        while let existing = Route.routeWithName(finalName) {
            if isWaypointsEqual(existing, reversedRoute) {
                return (name: finalName, existingRoute: existing)
            }

            finalName = "\(reversedRoute.name) (\(index))"
            index += 1
        }

        return (name: finalName, existingRoute: nil)
    }

    private static func addReferenceEntity(for waypoint: RouteWaypoint,
                                           telemetryContext: String?,
                                           notify: Bool,
                                           using spatialRead: any SpatialReadContract) async throws -> String? {
        if let marker = await spatialRead.referenceEntity(byID: waypoint.markerId) {
            try await RealmReferenceEntity.update(id: marker.id,
                                                  location: marker.coordinate.clCoordinate,
                                                  nickname: marker.nickname,
                                                  address: marker.estimatedAddress,
                                                  annotation: marker.annotation,
                                                  context: telemetryContext,
                                                  isTemp: false,
                                                  using: spatialRead)
            return marker.id
        }

        guard let importedReferenceEntity = waypoint.importedReferenceEntity else {
            return nil
        }

        if let entityKey = importedReferenceEntity.entityKey {
            return try await RealmReferenceEntity.add(entityKey: entityKey,
                                                      nickname: importedReferenceEntity.nickname,
                                                      estimatedAddress: importedReferenceEntity.estimatedAddress,
                                                      annotation: importedReferenceEntity.annotation,
                                                      context: telemetryContext,
                                                      notify: notify,
                                                      using: spatialRead)
        }

        let location = GenericLocation(coordinate: importedReferenceEntity.coordinate,
                                       name: importedReferenceEntity.nickname ?? "",
                                       address: importedReferenceEntity.estimatedAddress)
        return try await RealmReferenceEntity.add(location: location,
                                                  nickname: importedReferenceEntity.nickname,
                                                  estimatedAddress: importedReferenceEntity.estimatedAddress,
                                                  annotation: importedReferenceEntity.annotation,
                                                  temporary: false,
                                                  context: telemetryContext,
                                                  notify: notify,
                                                  using: spatialRead)
    }

    private static func persistAddedRoute(_ route: Route,
                                          firstWaypointCoordinate: CLLocationCoordinate2D? = nil) throws {
        try autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                throw RouteDataError.databaseError
            }

            var route = route
            let persistedFirstWaypointCoordinate = resolvedFirstWaypointCoordinate(for: route,
                                                                                  preferredCoordinate: firstWaypointCoordinate)
            route.firstWaypointLatitude = persistedFirstWaypointCoordinate?.latitude
            route.firstWaypointLongitude = persistedFirstWaypointCoordinate?.longitude

            if let existingRoute = database.object(ofType: RealmRoute.self, forPrimaryKey: route.id) {
                try update(id: existingRoute.id,
                           name: route.name,
                           description: route.routeDescription,
                           waypoints: route.waypoints,
                           firstWaypointCoordinate: persistedFirstWaypointCoordinate)
            } else {
                try database.write {
                    database.add(RealmRoute(route: route, firstWaypointCoordinate: persistedFirstWaypointCoordinate), update: .modified)
                }

                RouteRuntime.didPersistAddedRoute(route)
                syncRoutesToDirectUserStore(routeIDs: [route.id])
            }
        }
    }
    
    // MARK: Query All Routes
    
    static func object(forPrimaryKey key: String) -> Route? {
        if let store = directUserDataStore(),
           let route = try? store.route(byID: key) {
            return route
        }

        return autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                return nil
            }
            
            return database.object(ofType: RealmRoute.self, forPrimaryKey: key)?.domainModel
        }
    }

    private static func routeIDs(from routes: [Route],
                                 sortedBy sortedStyle: SortStyle,
                                 using store: GRDBUserDataStore? = nil) -> [String] {
        switch sortedStyle {
        case .alphanumeric:
            return routes
                .sorted(by: { $0.name < $1.name })
                .map(\.id)

        case .distance:
            let userLocation = RouteRuntime.currentUserLocation() ?? CLLocation(latitude: 0.0, longitude: 0.0)

            return routes
                .map { route -> (id: String, distance: CLLocationDistance) in
                    if let firstWaypointLocation = route.firstWaypointLocation {
                        return (id: route.id, distance: firstWaypointLocation.distance(from: userLocation))
                    }

                    guard let start = route.waypoints.ordered.first else {
                        return (id: route.id, distance: CLLocationDistance.greatestFiniteMagnitude)
                    }

                    let distance = store
                        .flatMap { try? $0.referenceEntity(byID: start.markerId) }?
                        .distanceToClosestLocation(from: userLocation)
                        ?? CLLocationDistance.greatestFiniteMagnitude

                    return (id: route.id, distance: distance)
                }
                .sorted { $0.distance < $1.distance }
                .map(\.id)
        }
    }
    
    static func objectKeys(sortedBy: SortStyle) -> [String] {
        if let store = directUserDataStore(),
           let routes = try? store.routes() {
            return routeIDs(from: routes, sortedBy: sortedBy, using: store)
        }

        return autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                return []
            }

            let routes = database.objects(RealmRoute.self).map(\.domainModel)
            return routeIDs(from: Array(routes), sortedBy: sortedBy)
        }
    }
    
    /// Async version of objectKeys for background sorting/filtering without blocking main actor
    private static func asyncObjectKeys(sortedBy: SortStyle, using spatialRead: any SpatialReadContract) async -> [String] {
        if sortedBy == .distance {
            return await distanceSortedRouteIDs(using: spatialRead)
        }

        return await spatialRead.routes()
            .sorted { $0.name < $1.name }
            .map(\.id)
    }

    private static func distanceSortedRouteIDs(using spatialRead: any SpatialReadContract) async -> [String] {
        let userLocation = RouteRuntime.currentUserLocation() ?? CLLocation(latitude: 0.0, longitude: 0.0)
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
    
    /// Finds a route by name in the Realm database
    static func routeWithName(_ name: String) -> Route? {
        if let store = directUserDataStore(),
           let route = try? store.route(named: name) {
            return route
        }

        return autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                return nil
            }
            
            return database.objects(RealmRoute.self)
                .filter("name == %@", name)
                .first?.domainModel
        }
    }
    
    // MARK: Add or Delete Routes

    /// Imports a route payload from cloud sync without route mutation side effects
    /// such as telemetry, notifications, or cloud write-back.
    static func importFromCloud(_ route: Route, firstWaypointCoordinate: CLLocationCoordinate2D? = nil) throws {
        try autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                throw RouteDataError.databaseError
            }

            let persistedFirstWaypointCoordinate = resolvedFirstWaypointCoordinate(for: route,
                                                                                  preferredCoordinate: firstWaypointCoordinate)
            let persistedRoute = RealmRoute(route: route,
                                            firstWaypointCoordinate: persistedFirstWaypointCoordinate)

            try database.write {
                database.add(persistedRoute, update: .modified)
            }

            syncRoutesToDirectUserStore(routeIDs: [persistedRoute.id])
        }
    }
    
    static func add(_ route: Route,
                    firstWaypointCoordinate: CLLocationCoordinate2D? = nil,
                    using spatialRead: any SpatialReadContract) async throws {
        var route = route

        for index in route.waypoints.indices {
            guard let markerId = try await addReferenceEntity(for: route.waypoints[index],
                                                              telemetryContext: "add_route",
                                                              notify: false,
                                                              using: spatialRead) else {
                continue
            }

            route.waypoints[index].markerId = markerId
        }

        let resolvedFirstWaypointCoordinate: CLLocationCoordinate2D?
        if let firstWaypointCoordinate {
            resolvedFirstWaypointCoordinate = firstWaypointCoordinate
        } else {
            resolvedFirstWaypointCoordinate = await self.firstWaypointCoordinate(for: route.waypoints, using: spatialRead)
        }

        try persistAddedRoute(route, firstWaypointCoordinate: resolvedFirstWaypointCoordinate)
    }
    
    static func delete(_ id: String) throws {
        try autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                throw RouteDataError.databaseError
            }
            
            guard let route = database.object(ofType: RealmRoute.self, forPrimaryKey: id) else {
                throw RouteDataError.doesNotExist
            }
            var affectedRouteIDs: [String] = []

            // Unlink reversed route if it exists
            if let reversedId = route.reversedRouteId,
               let reversedRoute = database.object(ofType: RealmRoute.self, forPrimaryKey: reversedId) {
                try database.write {
                    route.unlinkReversedRoute(reversedRoute)
                }
                affectedRouteIDs.append(reversedRoute.id)
            }

            RouteRuntime.willDeletePersistedRoute(route.domainModel)

            try database.write {
                database.delete(route)
            }

            RouteRuntime.didDeletePersistedRoute(id: id)
            syncRoutesToDirectUserStore(routeIDs: affectedRouteIDs, deletedRouteIDs: [id])
        }
    }
    
    static func deleteAll() throws {
        let store = try requireDirectUserDataStore(logContext: "route deletion")
        let routes = try store.routes()
        try routes.forEach {
            try delete($0.id)
        }
    }

    static func clearNew() throws {
        let database = try RealmHelper.getDatabaseRealm()
        let newRoutes = database.objects(RealmRoute.self).filter("isNew == true")

        guard !newRoutes.isEmpty else {
            return
        }

        try database.write {
            for route in newRoutes {
                route.isNew = false
            }
        }

        syncRoutesToDirectUserStore(routeIDs: Array(newRoutes.map(\.id)))
    }
    
    // MARK: Update Routes
    
    private static func onRouteDidUpdate(_ route: RealmRoute) {
        RouteRuntime.didPersistUpdatedRoute(route.domainModel)
    }
    
    static func updateLastSelectedDate(id: String, _ lastSelectedDate: Date = Date()) throws {
        try autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                throw RouteDataError.databaseError
            }
            
            guard let route = database.object(ofType: RealmRoute.self, forPrimaryKey: id) else {
                throw RouteDataError.doesNotExist
            }
            
            try database.write {
                route.lastSelectedDate = lastSelectedDate
            }

            onRouteDidUpdate(route)
            syncRoutesToDirectUserStore(routeIDs: [route.id])
        }
    }
    
    static func update(id: String,
                       name: String,
                       description: String?,
                       waypoints: [RouteWaypoint],
                       firstWaypointCoordinate: CLLocationCoordinate2D? = nil,
                       reversedRouteId: String? = nil) throws {
        try autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                throw RouteDataError.databaseError
            }
            
            guard let route = database.object(ofType: RealmRoute.self, forPrimaryKey: id) else {
                throw RouteDataError.doesNotExist
            }
            
            RouteRuntime.prepareForRouteMutationIfNeeded(id: route.id)

            let persistedFirstWaypointCoordinate = firstWaypointCoordinate
                ?? self.firstWaypointCoordinate(for: waypoints)
            var resolvedReversedRouteId = route.reversedRouteId
            var affectedRouteIDs: [String] = [route.id]
            
            try database.write {
                // Unlink reversed route if waypoints have changed
                if let existingReversedId = route.reversedRouteId,
                   let reversedRoute = database.object(ofType: RealmRoute.self, forPrimaryKey: existingReversedId),
                   !isWaypointsEqual(route.domainModel, reversedRoute.domainModel) {
                    route.unlinkReversedRoute(reversedRoute)
                    resolvedReversedRouteId = nil
                    affectedRouteIDs.append(reversedRoute.id)
                } else if let reversedRouteId {
                    resolvedReversedRouteId = reversedRouteId
                }
                
                route.applyRouteUpdate(name: name,
                                       routeDescription: description,
                                       waypoints: waypoints,
                                       firstWaypointCoordinate: persistedFirstWaypointCoordinate,
                                       reversedRouteId: resolvedReversedRouteId,
                                       at: Date())
            }
            
            onRouteDidUpdate(route)
            syncRoutesToDirectUserStore(routeIDs: affectedRouteIDs)
        }
    }

    static func update(id: String,
                       name: String,
                       description: String?,
                       waypoints: [RouteWaypoint],
                       firstWaypointCoordinate: CLLocationCoordinate2D? = nil,
                       reversedRouteId: String? = nil,
                       using spatialRead: any SpatialReadContract) async throws {
        let resolvedFirstWaypointCoordinate: CLLocationCoordinate2D?
        if let firstWaypointCoordinate {
            resolvedFirstWaypointCoordinate = firstWaypointCoordinate
        } else {
            resolvedFirstWaypointCoordinate = await self.firstWaypointCoordinate(for: waypoints, using: spatialRead)
        }

        try update(id: id,
                   name: name,
                   description: description,
                   waypoints: waypoints,
                   firstWaypointCoordinate: resolvedFirstWaypointCoordinate,
                   reversedRouteId: reversedRouteId)
    }
    
    // MARK: Add, Delete or Update Route Waypoints
    
    static func removeWaypoint(from route: Route,
                               markerId: String,
                               using spatialRead: any SpatialReadContract) async throws {
        guard let index = route.waypoints.firstIndex(where: { $0.markerId == markerId }) else {
            return
        }

        var waypoints = route.waypoints
        let waypointIndex = waypoints[index].index
        waypoints.remove(at: index)

        for i in waypoints.indices where waypoints[i].index > waypointIndex {
            waypoints[i].index -= 1
        }

        try await update(id: route.id,
                         name: route.name,
                         description: route.routeDescription,
                         waypoints: waypoints,
                         using: spatialRead)
    }

    private static func routesContaining(markerId: String,
                                         using spatialRead: any SpatialReadContract) async throws -> [Route] {
        await spatialRead.routes(containingMarkerID: markerId)
    }

    static func removeWaypointFromAllRoutes(markerId: String,
                                            using spatialRead: any SpatialReadContract) async throws {
        let routesContainingMarker = try await routesContaining(markerId: markerId,
                                                                using: spatialRead)

        for route in routesContainingMarker {
            try await removeWaypoint(from: route, markerId: markerId, using: spatialRead)
        }
    }
    
    static func updateWaypointInAllRoutes(markerId: String) throws {
        let store = try requireDirectUserDataStore(logContext: "route waypoint refresh for marker \(markerId)")
        let routesContainingMarker = try store.routes(containingMarkerID: markerId)

        try routesContainingMarker.forEach {
            guard let first = $0.waypoints.ordered.first else {
                return
            }
            
            guard first.markerId == markerId else {
                return
            }
            
            // Update the first waypoint
            try update(id: $0.id, name: $0.name, description: $0.routeDescription, waypoints: $0.waypoints)
        }
    }

    static func updateWaypointInAllRoutes(markerId: String,
                                          using spatialRead: any SpatialReadContract) async throws {
        let routesContainingMarker = try await routesContaining(markerId: markerId,
                                                                using: spatialRead)

        for route in routesContainingMarker {
            guard let first = route.waypoints.ordered.first else {
                continue
            }

            guard first.markerId == markerId else {
                continue
            }

            try await update(id: route.id,
                             name: route.name,
                             description: route.routeDescription,
                             waypoints: route.waypoints,
                             using: spatialRead)
        }
    }
    
    // MARK: Reverse a route
    
    /// Async-first reversed-route construction that hydrates first-waypoint coordinates
    /// through the read contract before route persistence.
    static func reversedRoute(from route: Route, using spatialRead: any SpatialReadContract) async -> Route? {
        guard !route.waypoints.isEmpty else { return nil }

        let orderedWaypoints = route.waypoints.ordered
        let reversedWaypoints = orderedWaypoints.reversed().enumerated().map { index, waypoint -> RouteWaypoint in
            var reversed = waypoint
            reversed.index = index
            return reversed
        }

        let firstWaypointCoordinate = await firstWaypointCoordinate(for: reversedWaypoints, using: spatialRead)
        let newName = RealmBackendSupportRuntime.localizedString("routes.reverse_name_format", route.name)
        return Route(name: newName,
                     description: route.routeDescription,
                     waypoints: reversedWaypoints,
                     firstWaypointCoordinate: firstWaypointCoordinate)
    }

    /// Checks whether two routes have the same ordered waypoints.
    static func isWaypointsEqual(_ route1: Route, _ route2: Route) -> Bool {
        let route1IDs = route1.waypoints.ordered.map { $0.markerId }
        let route2IDs = route2.waypoints.ordered.map { $0.markerId }
        return route1IDs == route2IDs
    }
    
}
