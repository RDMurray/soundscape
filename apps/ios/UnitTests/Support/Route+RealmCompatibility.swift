//
//  Route+RealmCompatibility.swift
//  UnitTests
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import CoreLocation
import RealmSwift
import SSDataContracts
import SSDataDomain
@testable import SoundscapeIOSRealm
@testable import Soundscape

@MainActor
extension Route {
    private static func compatibilityRealmRoute(forPrimaryKey key: String) -> Route? {
        autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                return nil
            }

            return database.object(ofType: RealmRoute.self, forPrimaryKey: key)?.domainModel
        }
    }

    private static func compatibilityUserDataStore() -> GRDBUserDataStore? {
        do {
            return try RealmGRDBUserDataStore.openDefaultStore()
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to open GRDB user-data store for transitional route sync: \(error)")
            return nil
        }
    }

    private static func requireCompatibilityUserDataStore(logContext: String) throws -> GRDBUserDataStore {
        guard let store = compatibilityUserDataStore() else {
            RealmBackendSupportRuntime.logAppError("Unable to open GRDB user-data store for \(logContext)")
            throw RouteDataError.databaseError
        }

        return store
    }

    private static func syncCompatibilityRoutes(routeIDs: [String], deletedRouteIDs: [String] = []) {
        guard let store = compatibilityUserDataStore() else {
            return
        }

        for routeID in Set(routeIDs) {
            guard let route = compatibilityRealmRoute(forPrimaryKey: routeID) else {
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

    private static func resolvedCompatibilityFirstWaypointCoordinate(
        for route: Route,
        preferredCoordinate: CLLocationCoordinate2D?
    ) -> CLLocationCoordinate2D? {
        if let preferredCoordinate {
            return preferredCoordinate
        }

        if let routeCoordinate = route.firstWaypointLocation?.coordinate {
            return routeCoordinate
        }

        return firstWaypointCoordinate(for: route.waypoints)
    }

    private static func compatibilityRouteIDs(
        from routes: [Route],
        sortedBy sortedStyle: Soundscape.SortStyle,
        using store: GRDBUserDataStore? = nil
    ) -> [String] {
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

    private static func onCompatibilityRouteDidUpdate(_ route: RealmRoute) {
        RouteRuntime.didPersistUpdatedRoute(route.domainModel)
    }

    static func object(forPrimaryKey key: String) -> Route? {
        guard let store = compatibilityUserDataStore() else {
            return nil
        }

        return try? store.route(byID: key)
    }

    static func objectKeys(sortedBy: Soundscape.SortStyle) -> [String] {
        guard let store = compatibilityUserDataStore(),
              let routes = try? store.routes() else {
            return []
        }

        return compatibilityRouteIDs(from: routes, sortedBy: sortedBy, using: store)
    }

    static func importFromCloud(_ route: Route, firstWaypointCoordinate: CLLocationCoordinate2D? = nil) throws {
        try autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                throw RouteDataError.databaseError
            }

            let persistedFirstWaypointCoordinate = resolvedCompatibilityFirstWaypointCoordinate(
                for: route,
                preferredCoordinate: firstWaypointCoordinate
            )
            let persistedRoute = RealmRoute(
                route: route,
                firstWaypointCoordinate: persistedFirstWaypointCoordinate
            )

            try database.write {
                database.add(persistedRoute, update: .modified)
            }

            syncCompatibilityRoutes(routeIDs: [persistedRoute.id])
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
            syncCompatibilityRoutes(routeIDs: affectedRouteIDs, deletedRouteIDs: [id])
        }
    }

    static func deleteAll() throws {
        let store = try requireCompatibilityUserDataStore(logContext: "route deletion")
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

        syncCompatibilityRoutes(routeIDs: Array(newRoutes.map(\.id)))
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

            onCompatibilityRouteDidUpdate(route)
            syncCompatibilityRoutes(routeIDs: [route.id])
        }
    }

    static func update(
        id: String,
        name: String,
        description: String?,
        waypoints: [RouteWaypoint],
        firstWaypointCoordinate: CLLocationCoordinate2D? = nil,
        reversedRouteId: String? = nil
    ) throws {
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
                if let existingReversedId = route.reversedRouteId,
                   let reversedRoute = database.object(ofType: RealmRoute.self, forPrimaryKey: existingReversedId),
                   !isWaypointsEqual(route.domainModel, reversedRoute.domainModel) {
                    route.unlinkReversedRoute(reversedRoute)
                    resolvedReversedRouteId = nil
                    affectedRouteIDs.append(reversedRoute.id)
                } else if let reversedRouteId {
                    resolvedReversedRouteId = reversedRouteId
                }

                route.applyRouteUpdate(
                    name: name,
                    routeDescription: description,
                    waypoints: waypoints,
                    firstWaypointCoordinate: persistedFirstWaypointCoordinate,
                    reversedRouteId: resolvedReversedRouteId,
                    at: Date()
                )
            }

            onCompatibilityRouteDidUpdate(route)
            syncCompatibilityRoutes(routeIDs: affectedRouteIDs)
        }
    }

    static func isWaypointsEqual(_ route1: Route, _ route2: Route) -> Bool {
        let route1IDs = route1.waypoints.ordered.map { $0.markerId }
        let route2IDs = route2.waypoints.ordered.map { $0.markerId }
        return route1IDs == route2IDs
    }
}
