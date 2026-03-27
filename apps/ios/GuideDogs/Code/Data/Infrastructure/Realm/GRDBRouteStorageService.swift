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
import SSGeo

@MainActor
public struct GRDBRouteStorageService: RouteStorageService {
    private let store: GRDBUserDataStore
    private let spatialRead: any SpatialReadContract

    public init(store: GRDBUserDataStore, spatialRead: any SoundscapeIOSData.SpatialReadContract) {
        self.store = store
        self.spatialRead = spatialRead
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
        let routes = await routes()

        guard sortOrder == .distance else {
            return routes.sorted { $0.name < $1.name }.map(\.id)
        }

        let referenceLocation = userLocation ?? SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 0.0, longitude: 0.0))
        let routeDistances: [(id: String, distance: Double)] = await withTaskGroup(of: (id: String, distance: Double).self) { group in
            for route in routes {
                group.addTask {
                    guard let start = route.waypoints.ordered.first else {
                        return (id: route.id, distance: Double.greatestFiniteMagnitude)
                    }

                    let distance = await distanceToClosestLocation(forMarkerID: start.markerId, from: referenceLocation)
                        ?? Double.greatestFiniteMagnitude

                    return (id: route.id, distance: distance)
                }
            }

            var results: [(id: String, distance: Double)] = []
            for await routeDistance in group {
                results.append(routeDistance)
            }
            return results
        }

        return routeDistances.sorted { $0.distance < $1.distance }.map(\.id)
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
        guard let route = await route(byID: id) else {
            return nil
        }

        return RouteReadMetadata(id: route.id, lastUpdatedDate: route.lastUpdatedDate)
    }

    public func routeParameters(byID id: String, context: RouteParameters.Context) async -> RouteParameters? {
        guard let route = await route(byID: id) else {
            return nil
        }

        return await routeParameters(for: route, context: context)
    }

    public func routeParameters(for route: Route, context: RouteParameters.Context) async -> RouteParameters? {
        var waypoints: [RouteWaypointParameters] = []
        waypoints.reserveCapacity(route.waypoints.count)

        let referenceService = GRDBReferenceStorageService(store: store, spatialRead: spatialRead)
        for waypoint in route.waypoints {
            let marker = await referenceService.markerParameters(byID: waypoint.markerId)
            waypoints.append(RouteWaypointParameters(index: waypoint.index, markerId: waypoint.markerId, marker: marker))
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

    public func routeParametersForBackup() async -> [RouteParameters] {
        let storedRoutes = await routes()
        var parameters: [RouteParameters] = []
        parameters.reserveCapacity(storedRoutes.count)

        for route in storedRoutes {
            if let routeParameters = await routeParameters(for: route, context: .backup) {
                parameters.append(routeParameters)
            }
        }

        return parameters
    }

    public func firstWaypointCoordinate(for waypoints: [RouteWaypointParameters]) async -> CLLocationCoordinate2D? {
        guard let first = waypoints.min(by: { $0.index < $1.index }) else {
            return nil
        }

        if let coordinate = first.marker?.location.coordinate {
            return CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude)
        }

        if let reference = try? store.referenceEntity(byID: first.markerId) {
            return reference.coordinate.clCoordinate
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
        let persistedRoute = try await prepareRouteForPersistence(request.makeRoute(), ensureWaypointReferences: true)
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

        let updatedRoute = try await prepareRouteForPersistence(existing, ensureWaypointReferences: false)
        let finalRoute = try await unlinkReversedRouteIfNeeded(existing: try store.route(byID: id), updated: updatedRoute)
        try store.persistRoute(finalRoute)
        RouteRuntime.didPersistUpdatedRoute(finalRoute)
    }

    public func importRoute(_ route: Route, with request: RoutePersistenceRequest) async throws {
        let candidate = request.applied(to: route)
        let persistedRoute = try await prepareRouteForPersistence(candidate, ensureWaypointReferences: true)

        if try store.route(byID: route.id) != nil {
            RouteRuntime.prepareForRouteMutationIfNeeded(id: route.id)
            let finalRoute = try await unlinkReversedRouteIfNeeded(existing: try store.route(byID: route.id), updated: persistedRoute)
            try store.persistRoute(finalRoute)
            RouteRuntime.didPersistUpdatedRoute(finalRoute)
        } else {
            try store.persistRoute(persistedRoute)
            RouteRuntime.didPersistAddedRoute(persistedRoute)
        }
    }

    public func importRouteFromCloud(_ route: Route) async throws {
        let persistedRoute = try await prepareRouteForPersistence(route, ensureWaypointReferences: false)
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
        if let reversedId = route.reversedRouteId,
           let existing = try store.route(byID: reversedId) {
            return existing
        }

        guard !route.waypoints.isEmpty else {
            return nil
        }

        let reversedWaypoints = route.waypoints.ordered.reversed().enumerated().map { index, waypoint -> RouteWaypoint in
            var reversed = waypoint
            reversed.index = index
            return reversed
        }

        let firstWaypointCoordinate = await resolvedFirstWaypointCoordinate(for: reversedWaypoints)
        let baseName = RealmBackendSupportRuntime.localizedString("routes.reverse_name_format", route.name)
        var reversedRoute = Route(name: baseName,
                                  description: route.routeDescription,
                                  waypoints: reversedWaypoints,
                                  firstWaypointCoordinate: firstWaypointCoordinate)

        let existingRoutes = try store.routes()
        var finalName = baseName
        var suffix = 2
        while let existing = existingRoutes.first(where: { $0.name == finalName }) {
            let existingIDs = existing.waypoints.ordered.map(\.markerId)
            let reversedIDs = reversedRoute.waypoints.ordered.map(\.markerId)
            if existingIDs == reversedIDs {
                return existing
            }

            finalName = "\(baseName) (\(suffix))"
            suffix += 1
        }

        reversedRoute.name = finalName

        try store.persistRoute(reversedRoute)
        RouteRuntime.didPersistAddedRoute(reversedRoute)

        var original = route
        original.reversedRouteId = reversedRoute.id
        reversedRoute.reversedRouteId = original.id
        original.lastUpdatedDate = Date()
        reversedRoute.lastUpdatedDate = original.lastUpdatedDate

        try store.persistRoute(original)
        try store.persistRoute(reversedRoute)
        RouteRuntime.didPersistUpdatedRoute(original)
        RouteRuntime.didPersistUpdatedRoute(reversedRoute)

        return try store.route(byID: reversedRoute.id) ?? reversedRoute
    }

    func removeWaypointFromAllRoutes(markerId: String) async throws {
        let routesContainingMarker = try store.routes(containingMarkerID: markerId)

        for route in routesContainingMarker {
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
            let resolvedCoordinate = await resolvedFirstWaypointCoordinate(for: updatedRoute.waypoints)
            updatedRoute.firstWaypointLatitude = resolvedCoordinate?.latitude
            updatedRoute.firstWaypointLongitude = resolvedCoordinate?.longitude
            let finalRoute = try await unlinkReversedRouteIfNeeded(existing: route, updated: updatedRoute)
            try store.persistRoute(finalRoute)
            RouteRuntime.didPersistUpdatedRoute(finalRoute)
        }
    }

    func updateWaypointInAllRoutes(markerId: String) async throws {
        let routesContainingMarker = try store.routes(containingMarkerID: markerId)

        for route in routesContainingMarker {
            guard route.waypoints.ordered.first?.markerId == markerId else {
                continue
            }

            var updatedRoute = route
            updatedRoute.lastUpdatedDate = Date()
            let resolvedCoordinate = await resolvedFirstWaypointCoordinate(for: updatedRoute.waypoints)
            updatedRoute.firstWaypointLatitude = resolvedCoordinate?.latitude
            updatedRoute.firstWaypointLongitude = resolvedCoordinate?.longitude
            try store.persistRoute(updatedRoute)
            RouteRuntime.didPersistUpdatedRoute(updatedRoute)
        }
    }

    private func prepareRouteForPersistence(_ route: Route, ensureWaypointReferences: Bool) async throws -> Route {
        var persistedRoute = route

        if ensureWaypointReferences {
            let referenceService = GRDBReferenceStorageService(store: store, spatialRead: spatialRead)
            for index in persistedRoute.waypoints.indices {
                guard let markerID = try await persistedWaypointMarkerID(
                    for: persistedRoute.waypoints[index],
                    using: referenceService
                ) else {
                    continue
                }

                persistedRoute.waypoints[index].markerId = markerID
            }
        }

        let coordinate = await resolvedFirstWaypointCoordinate(
            for: persistedRoute.waypoints,
            preferredCoordinate: persistedRoute.firstWaypointLocation?.coordinate
        )
        persistedRoute.firstWaypointLatitude = coordinate?.latitude
        persistedRoute.firstWaypointLongitude = coordinate?.longitude
        return persistedRoute
    }

    private func persistedWaypointMarkerID(
        for waypoint: RouteWaypoint,
        using referenceService: GRDBReferenceStorageService
    ) async throws -> String? {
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

    private func resolvedFirstWaypointCoordinate(
        for waypoints: [RouteWaypoint],
        preferredCoordinate: CLLocationCoordinate2D? = nil
    ) async -> CLLocationCoordinate2D? {
        if let preferredCoordinate {
            return preferredCoordinate
        }

        guard let first = waypoints.ordered.first else {
            return nil
        }

        if let reference = try? store.referenceEntity(byID: first.markerId) {
            return reference.coordinate.clCoordinate
        }

        if let importedReferenceEntity = first.importedReferenceEntity {
            return importedReferenceEntity.coordinate.clCoordinate
        }

        guard let reference = await spatialRead.referenceEntity(byID: first.markerId) else {
            return nil
        }

        return reference.coordinate.clCoordinate
    }

    private func distanceToClosestLocation(forMarkerID markerID: String, from location: SSGeoLocation) async -> Double? {
        if let reference = try? store.referenceEntity(byID: markerID) {
            if let entityKey = reference.entityKey,
               let poi = await spatialRead.poi(byKey: entityKey) {
                return poi.distanceToClosestLocation(from: location, useEntranceIfAvailable: true)
            }

            return SSGeoMath.distanceMeters(from: location.coordinate, to: reference.coordinate)
        }

        return await spatialRead.distanceToClosestLocation(forMarkerID: markerID, from: location)
    }

    private func unlinkReversedRouteIfNeeded(existing: Route?, updated: Route) async throws -> Route {
        guard let existing else {
            return updated
        }

        let existingWaypointIDs = existing.waypoints.ordered.map(\.markerId)
        let updatedWaypointIDs = updated.waypoints.ordered.map(\.markerId)
        guard existing.reversedRouteId != nil, existingWaypointIDs != updatedWaypointIDs else {
            return updated
        }

        if let reversedRouteID = existing.reversedRouteId,
           var reversedRoute = try store.route(byID: reversedRouteID) {
            reversedRoute.reversedRouteId = nil
            reversedRoute.lastUpdatedDate = Date()
            try store.persistRoute(reversedRoute)
            RouteRuntime.didPersistUpdatedRoute(reversedRoute)
        }

        var unlinkedRoute = updated
        unlinkedRoute.reversedRouteId = nil
        return unlinkedRoute
    }
}
