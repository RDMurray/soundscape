//
//  Route+Realm.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import RealmSwift
import SSDataContracts
import SSDataDomain

@MainActor
extension Route {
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

    static func updateWaypointInAllRoutes(markerId: String) throws {
        let store = try requireDirectUserDataStore(logContext: "route waypoint refresh for marker \(markerId)")
        let database = try RealmHelper.getDatabaseRealm()
        let routesContainingMarker = try store.routes(containingMarkerID: markerId)

        for route in routesContainingMarker {
            guard route.waypoints.ordered.first?.markerId == markerId,
                  let persistedRoute = database.object(ofType: RealmRoute.self, forPrimaryKey: route.id) else {
                continue
            }

            RouteRuntime.prepareForRouteMutationIfNeeded(id: persistedRoute.id)
            let firstWaypointCoordinate = Route.firstWaypointCoordinate(for: route.waypoints)

            try database.write {
                persistedRoute.applyRouteUpdate(
                    name: route.name,
                    routeDescription: route.routeDescription,
                    waypoints: route.waypoints,
                    firstWaypointCoordinate: firstWaypointCoordinate,
                    reversedRouteId: persistedRoute.reversedRouteId,
                    at: Date()
                )
            }

            RouteRuntime.didPersistUpdatedRoute(persistedRoute.domainModel)
            try store.persistRoute(persistedRoute.domainModel)
        }
    }
}
