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
        let service = GRDBRouteStorageService(store: store, spatialRead: StubSpatialRead())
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

        let ids = await GRDBRouteStorageService(store: store, spatialRead: StubSpatialRead()).routeIDs(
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
        realmUserDataLoader: { ([], []) }
    )
}

@MainActor
private final class StubSpatialRead: SoundscapeIOSData.SpatialReadContract {
    var poiByKey: [String: POI] = [:]

    func routes() async -> [Route] { [] }
    func route(byKey key: String) async -> Route? { nil }
    func routeMetadata(byKey key: String) async -> RouteReadMetadata? { nil }
    func routes(containingMarkerID markerID: String) async -> [Route] { [] }
    func routeParameters(byKey key: String, context: RouteParameters.Context) async -> RouteParameters? { nil }
    func routeParametersForBackup() async -> [RouteParameters] { [] }
    func referenceEntity(byID id: String) async -> ReferenceEntity? { nil }
    func referenceCallout(byID id: String) async -> ReferenceCalloutReadData? { nil }
    func distanceToClosestLocation(forMarkerID id: String, from location: SSGeoLocation) async -> Double? { nil }
    func referenceMetadata(byID id: String) async -> ReferenceReadMetadata? { nil }
    func referenceMetadata(byEntityKey key: String) async -> ReferenceReadMetadata? { nil }
    func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? { nil }
    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? { nil }
    func referenceEntities() async -> [ReferenceEntity] { [] }
    func cachedAddressRecords() async -> [AddressCacheRecord] { [] }
    func estimatedAddress(near location: SSGeoLocation) async -> EstimatedAddressReadData? { nil }
    func referenceEntities(near coordinate: SSGeoCoordinate, rangeMeters: Double) async -> [ReferenceEntity] { [] }
    func markerParameters(byID id: String) async -> MarkerParameters? { nil }
    func markerParameters(byCoordinate coordinate: SSGeoCoordinate) async -> MarkerParameters? { nil }
    func markerParameters(byEntityKey key: String) async -> MarkerParameters? { nil }
    func markerParametersForBackup() async -> [MarkerParameters] { [] }
    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? { nil }
    func recentlySelectedPOIs() async -> [POI] { [] }
    func poi(byKey key: String) async -> POI? { poiByKey[key] }
    func road(byKey key: String) async -> Road? { nil }
    func roadType(forKey key: String) async -> String? { nil }
    func roadIsRoundabout(forKey key: String) async -> Bool { false }
    func roadCoordinates(forKey key: String) async -> [SSGeoCoordinate]? { nil }
    func intersections(forRoadKey key: String) async -> [SoundscapeIOSData.Intersection] { [] }
    func roads(forIntersectionKey key: String) async -> [Road] { [] }
    func tileSnapshots(around location: SSGeoLocation, radiusMeters: Double, zoomLevel: UInt) async -> [SpatialDataTileSnapshot] { [] }
    func tiles(forDestinations: Bool, forReferences: Bool, at zoomLevel: UInt, destination: ReferenceEntity?) async -> Set<VectorTile> { [] }
    func genericLocations(near location: SSGeoLocation, rangeMeters: Double?) async -> [POI] { [] }
}
