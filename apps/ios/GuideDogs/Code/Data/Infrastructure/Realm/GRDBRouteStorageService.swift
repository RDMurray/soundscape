//
//  GRDBRouteStorageService.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import CoreLocation
import Foundation
import SoundscapeIOSData
import SSDataContracts
import SSDataDomain
import SSGRDB
import SSGeo

@MainActor
public struct GRDBRouteStorageService: RouteStorageService {
    private let store: GRDBUserDataStore
    private let resolvePointOfInterestByKey: @MainActor (String) async -> POI?

    public init(
        store: GRDBUserDataStore,
        resolvePointOfInterestByKey: (@MainActor (String) async -> POI?)? = nil
    ) {
        self.store = store
        self.resolvePointOfInterestByKey = resolvePointOfInterestByKey ?? { key in
            await GRDBPointOfInterestStorageService().pointOfInterest(byKey: key)
        }
    }

    public func routes() async -> [Route] {
        do {
            return try store.routes()
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load routes from GRDB: \(error)")
            return []
        }
    }

    public func routeIDs(sortedBy sortOrder: StorageListSortOrder, userLocation: SSGeoLocation?) async -> [String] {
        let directSortOrder: GRDBRouteListSortOrder = sortOrder == .distance ? .distance : .alphanumeric

        do {
            return try await store.routeIDs(sortedBy: directSortOrder, userLocation: userLocation) { markerID, location in
                await store.distanceToClosestLocation(
                    forMarkerID: markerID,
                    from: location,
                    resolvePointOfInterestByKey: resolvePointOfInterestByKey
                )
            }
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load sorted route IDs from GRDB: \(error)")
            return []
        }
    }

    public func route(byID id: String) async -> Route? {
        do {
            return try store.route(byID: id)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load route \(id) from GRDB: \(error)")
            return nil
        }
    }

    public func routeMetadata(byID id: String) async -> RouteReadMetadata? {
        do {
            return try store.routeMetadata(byID: id)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load route metadata \(id) from GRDB: \(error)")
            return nil
        }
    }

    public func routeParameters(byID id: String, context: RouteParameters.Context) async -> RouteParameters? {
        let referenceService = GRDBReferenceStorageService(
            store: store,
            resolvePointOfInterestByKey: resolvePointOfInterestByKey
        )

        do {
            return try await store.routeParameters(byID: id, context: context) { markerID in
                await referenceService.markerParameters(byID: markerID)
            }
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load route parameters \(id) from GRDB: \(error)")
            return nil
        }
    }

    public func routeParameters(for route: Route, context: RouteParameters.Context) async -> RouteParameters? {
        let referenceService = GRDBReferenceStorageService(
            store: store,
            resolvePointOfInterestByKey: resolvePointOfInterestByKey
        )

        return await store.routeParameters(for: route, context: context) { markerID in
            await referenceService.markerParameters(byID: markerID)
        }
    }

    public func routeParametersForBackup() async -> [RouteParameters] {
        let referenceService = GRDBReferenceStorageService(
            store: store,
            resolvePointOfInterestByKey: resolvePointOfInterestByKey
        )

        do {
            return try await store.routeParametersForBackup { markerID in
                await referenceService.markerParameters(byID: markerID)
            }
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load route backup parameters from GRDB: \(error)")
            return []
        }
    }

    public func firstWaypointCoordinate(for waypoints: [RouteWaypointParameters]) async -> CLLocationCoordinate2D? {
        try? store.firstWaypointCoordinate(for: waypoints)?.clCoordinate
    }

    public func containsRoute(id: String) async -> Bool {
        do {
            return try store.containsRoute(id: id)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to test route existence for \(id) in GRDB: \(error)")
            return false
        }
    }

    public func addRoute(_ request: RoutePersistenceRequest) async throws {
        let persistedRoute = try await store.prepareRouteForPersistence(
            request.makeRoute(),
            preferredCoordinate: request.resolvedFirstWaypointCoordinate,
            ensureWaypointReferences: true
        ) { waypoint in
            try await persistedWaypointMarkerID(for: waypoint)
        }
        try store.persistRoute(persistedRoute)
        RouteRuntime.didPersistAddedRoute(persistedRoute)
    }

    public func updateRoute(id: String, with request: RoutePersistenceRequest) async throws {
        guard var existing = try store.route(byID: id) else {
            throw RouteDataError.doesNotExist
        }

        RouteRuntime.prepareForRouteMutationIfNeeded(id: id)

        existing.name = request.name
        existing.routeDescription = request.routeDescription
        existing.waypoints = request.waypoints
        existing.firstWaypointLatitude = request.resolvedFirstWaypointCoordinate?.latitude
        existing.firstWaypointLongitude = request.resolvedFirstWaypointCoordinate?.longitude
        existing.lastUpdatedDate = Date()

        let updatedRoute = try await store.prepareRouteForPersistence(
            existing,
            preferredCoordinate: request.resolvedFirstWaypointCoordinate,
            ensureWaypointReferences: false
        ) { _ in nil }
        let finalMutation = try store.unlinkReversedRouteIfNeeded(existing: try store.route(byID: id), updated: updatedRoute)
        if let unlinkedReversedRoute = finalMutation.unlinkedReversedRoute {
            RouteRuntime.didPersistUpdatedRoute(unlinkedReversedRoute)
        }
        try store.persistRoute(finalMutation.updatedRoute)
        RouteRuntime.didPersistUpdatedRoute(finalMutation.updatedRoute)
    }

    public func importRoute(_ route: Route, with request: RoutePersistenceRequest) async throws {
        let candidate = request.applied(to: route)
        let persistedRoute = try await store.prepareRouteForPersistence(
            candidate,
            preferredCoordinate: request.resolvedFirstWaypointCoordinate,
            ensureWaypointReferences: true
        ) { waypoint in
            try await persistedWaypointMarkerID(for: waypoint)
        }

        if try store.route(byID: route.id) != nil {
            RouteRuntime.prepareForRouteMutationIfNeeded(id: route.id)
            let finalMutation = try store.unlinkReversedRouteIfNeeded(existing: try store.route(byID: route.id), updated: persistedRoute)
            if let unlinkedReversedRoute = finalMutation.unlinkedReversedRoute {
                RouteRuntime.didPersistUpdatedRoute(unlinkedReversedRoute)
            }
            try store.persistRoute(finalMutation.updatedRoute)
            RouteRuntime.didPersistUpdatedRoute(finalMutation.updatedRoute)
        } else {
            try store.persistRoute(persistedRoute)
            RouteRuntime.didPersistAddedRoute(persistedRoute)
        }
    }

    public func importRouteFromCloud(_ route: Route) async throws {
        let persistedRoute = try await store.prepareRouteForPersistence(
            route,
            preferredCoordinate: route.firstWaypointLocation?.coordinate.ssGeoCoordinate,
            ensureWaypointReferences: false
        ) { _ in nil }
        try store.persistRoute(persistedRoute)
    }

    public func markRouteSelected(id: String) async throws {
        guard let updatedRoute = try store.markRouteSelected(id: id, at: Date()) else {
            return
        }

        RouteRuntime.didPersistUpdatedRoute(updatedRoute)
    }

    public func deleteRoute(id: String) async throws {
        guard let route = try store.route(byID: id) else {
            return
        }

        RouteRuntime.willDeletePersistedRoute(route)
        _ = try store.deleteRoute(id: id)
        RouteRuntime.didDeletePersistedRoute(id: id)
    }

    public func removeAllRoutes() async throws {
        let storedRoutes = try store.routes()
        for route in storedRoutes {
            try await deleteRoute(id: route.id)
        }
    }

    public func createReversedRoute(from route: Route) async throws -> Route? {
        let baseName = RealmBackendSupportRuntime.localizedString("routes.reverse_name_format", route.name)
        switch try store.createReversedRoute(from: route, baseName: baseName) {
        case .none:
            return nil
        case .some(.existing(let existing)):
            return existing
        case .some(.created(let addedReversedRoute, let linkedOriginalRoute, let linkedReversedRoute)):
            RouteRuntime.didPersistAddedRoute(addedReversedRoute)
            RouteRuntime.didPersistUpdatedRoute(linkedOriginalRoute)
            RouteRuntime.didPersistUpdatedRoute(linkedReversedRoute)
            return linkedReversedRoute
        }
    }

    func removeWaypointFromAllRoutes(markerId: String) async throws {
        for mutation in try store.removeWaypointFromAllRoutes(markerId: markerId) {
            if let unlinkedReversedRoute = mutation.unlinkedReversedRoute {
                RouteRuntime.didPersistUpdatedRoute(unlinkedReversedRoute)
            }
            RouteRuntime.didPersistUpdatedRoute(mutation.updatedRoute)
        }
    }

    func updateWaypointInAllRoutes(markerId: String) async throws {
        for mutation in try store.updateWaypointInAllRoutes(markerId: markerId) {
            RouteRuntime.didPersistUpdatedRoute(mutation.updatedRoute)
        }
    }

    private func persistedWaypointMarkerID(for waypoint: RouteWaypoint) async throws -> String? {
        let referenceService = GRDBReferenceStorageService(
            store: store,
            resolvePointOfInterestByKey: resolvePointOfInterestByKey
        )

        if let existing = try store.referenceEntity(byID: waypoint.markerId) {
            try await referenceService.updateReferenceEntity(
                id: existing.id,
                location: existing.coordinate,
                nickname: existing.nickname,
                estimatedAddress: existing.estimatedAddress,
                annotation: existing.annotation
            )
            return existing.id
        }

        guard let importedReferenceEntity = waypoint.importedReferenceEntity else {
            return nil
        }

        if let entityKey = importedReferenceEntity.entityKey {
            return try await referenceService.addReferenceEntity(
                entityKey: entityKey,
                nickname: importedReferenceEntity.nickname,
                estimatedAddress: importedReferenceEntity.estimatedAddress,
                annotation: importedReferenceEntity.annotation
            )
        }

        let location = GenericLocation(
            coordinate: importedReferenceEntity.coordinate,
            name: importedReferenceEntity.nickname ?? "",
            address: importedReferenceEntity.estimatedAddress
        )
        return try await referenceService.addReferenceEntity(
            location: location,
            nickname: importedReferenceEntity.nickname,
            estimatedAddress: importedReferenceEntity.estimatedAddress,
            annotation: importedReferenceEntity.annotation
        )
    }
}
