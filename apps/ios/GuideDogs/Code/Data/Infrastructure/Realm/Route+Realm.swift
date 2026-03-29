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
            return try RealmGRDBUserDataStore.openDefaultStore()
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
        guard let store = directUserDataStore() else {
            return nil
        }

        return try? store.route(byID: key)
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
                        .distanceToClosestLocation(from: userLocation, resolvedPointOfInterest: nil)
                        ?? CLLocationDistance.greatestFiniteMagnitude

                    return (id: route.id, distance: distance)
                }
                .sorted { $0.distance < $1.distance }
                .map(\.id)
        }
    }
    
    static func objectKeys(sortedBy: SortStyle) -> [String] {
        guard let store = directUserDataStore(),
              let routes = try? store.routes() else {
            return []
        }

        return routeIDs(from: routes, sortedBy: sortedBy, using: store)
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

    /// Checks whether two routes have the same ordered waypoints.
    static func isWaypointsEqual(_ route1: Route, _ route2: Route) -> Bool {
        let route1IDs = route1.waypoints.ordered.map { $0.markerId }
        let route2IDs = route2.waypoints.ordered.map { $0.markerId }
        return route1IDs == route2IDs
    }
    
}
