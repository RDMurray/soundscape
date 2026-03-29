// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import Testing

import SoundscapeIOSData
@testable import SoundscapeIOSRealm

struct GRDBRouteStorageServiceTests {
    @Test
    @MainActor
    func addsRoutesAndReadsParametersFromDirectStore() async throws {
        installNoOpRuntimeIntegrations()
        let store = try makeUserDataStore()
        let services = makeGRDBStorageServiceTestSupport(
            store: store,
            cacheService: GRDBSpatialCacheMaintenanceService(databaseURL: makeIsolatedCacheDatabaseURL())
        )
        let service = services.routeStorage
        let waypointReference = ReferenceEntity(
            id: "imported-marker",
            entityKey: nil,
            lastUpdatedDate: nil,
            lastSelectedDate: nil,
            isNew: false,
            isTemp: false,
            coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493),
            nickname: "Marker",
            estimatedAddress: "Seattle",
            annotation: nil
        )

        try await service.addRoute(
            RoutePersistenceRequest(
                name: "Commute",
                routeDescription: "Morning",
                waypoints: [RouteWaypoint(index: 0, markerId: "missing-marker", importedReferenceEntity: waypointReference)],
                firstWaypointCoordinate: nil
            )
        )

        let routes = await service.routes()
        #expect(routes.count == 1)
        let route = routes[0]
        let fetched = await service.route(byID: route.id)
        let parameters = await service.routeParameters(byID: route.id, context: .backup)
        let persistedMarkerID = fetched?.waypoints.first?.markerId

        #expect(fetched?.name == "Commute")
        #expect(fetched?.waypoints.count == 1)
        #expect(persistedMarkerID != nil)
        #expect(parameters?.waypoints.count == 1)
        #expect(parameters?.waypoints.first?.marker?.id == persistedMarkerID)
        #expect(parameters?.waypoints.first?.marker?.nickname == "Marker")
    }

    @Test
    @MainActor
    func sortsRoutesByDistanceUsingDirectReferenceStore() async throws {
        installNoOpRuntimeIntegrations()
        let store = try makeUserDataStore()
        try store.persistReference(
            ReferenceEntity(
                id: "marker-near",
                entityKey: nil,
                lastUpdatedDate: nil,
                lastSelectedDate: nil,
                isNew: false,
                isTemp: false,
                coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493),
                nickname: "Near",
                estimatedAddress: nil,
                annotation: nil
            )
        )
        try store.persistReference(
            ReferenceEntity(
                id: "marker-far",
                entityKey: nil,
                lastUpdatedDate: nil,
                lastSelectedDate: nil,
                isNew: false,
                isTemp: false,
                coordinate: SSGeoCoordinate(latitude: 47.6305, longitude: -122.3593),
                nickname: "Far",
                estimatedAddress: nil,
                annotation: nil
            )
        )
        try store.persistRoute(makeRoute(id: "route-far", name: "Far", markerID: "marker-far"))
        try store.persistRoute(makeRoute(id: "route-near", name: "Near", markerID: "marker-near"))

        let services = makeGRDBStorageServiceTestSupport(
            store: store,
            cacheService: GRDBSpatialCacheMaintenanceService(databaseURL: makeIsolatedCacheDatabaseURL())
        )
        let ids = await services.routeStorage.routeIDs(
            sortedBy: .distance,
            userLocation: SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493))
        )

        #expect(ids == ["route-near", "route-far"])
    }
}

@MainActor
private func installNoOpRuntimeIntegrations() {
    RouteRuntime.configure(
        with: .init(
            currentUserLocation: { nil },
            activeRouteDatabaseID: { nil },
            deactivateActiveBehavior: {},
            storeRouteInCloud: { _ in },
            updateRouteInCloud: { _ in },
            removeRouteFromCloud: { _ in },
            currentMotionActivityRawValue: { "unknown" },
            didAddRoute: { _ in },
            didUpdateRoute: { _ in },
            didDeleteRoute: { _ in }
        )
    )

    ReferenceEntityRuntime.configure(
        with: .init(
            updateReferenceInCloud: { _ in },
            removeReferenceFromCloud: { _ in },
            didAddReferenceEntity: { _, _, _, _, _ in },
            didUpdateReferenceEntity: { _, _, _ in },
            notifyReferenceEntityUpdated: { _ in },
            notifyReferenceEntityRemoved: { _ in },
            didRemoveReferenceEntity: { _ in },
            setDestinationTemporaryIfMatchingID: { _ in false },
            clearDestinationForCacheReset: {},
            removeCalloutHistoryForMarkerID: { _ in }
        )
    )
}

@MainActor
private func makeRoute(id: String, name: String, markerID: String) -> Route {
    let timestamp = Date(timeIntervalSince1970: 0)

    return Route(
        id: id,
        name: name,
        routeDescription: nil,
        waypoints: [RouteWaypoint(index: 0, markerId: markerID, importedReferenceEntity: nil)],
        firstWaypointLatitude: nil,
        firstWaypointLongitude: nil,
        isNew: false,
        createdDate: timestamp,
        lastUpdatedDate: timestamp,
        lastSelectedDate: timestamp,
        reversedRouteId: nil
    )
}

@MainActor
private func makeUserDataStore() throws -> GRDBUserDataStore {
    try GRDBUserDataStore(
        databaseURL: FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("sqlite"),
        userDataLoader: { ([], []) }
    )
}
