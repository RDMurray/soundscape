// Copyright (c) Soundscape Community Contributers.

import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import Testing

import SoundscapeIOSData
@testable import SoundscapeIOSRealm

struct GRDBReferenceStorageServiceTests {
    @Test
    @MainActor
    func storesEntityKeyMarkersInDirectStore() async throws {
        installReferenceRuntimeIntegrations()
        let store = try makeReferenceStore()
        let poi = TestPOI(
            key: "osm-1",
            name: "Coffee Shop",
            coordinate: SSGeoCoordinate(latitude: 47.6206, longitude: -122.3490)
        )
        let read = StubReferenceSpatialRead()
        read.poiByKey["osm-1"] = poi
        let service = GRDBReferenceStorageService(store: store, spatialRead: read)

        let id = try await service.addReferenceEntity(
            entityKey: "osm-1",
            nickname: "Coffee",
            estimatedAddress: "Seattle",
            annotation: "Favorite"
        )

        let reference = await service.referenceEntity(byID: id)
        let parameters = await service.markerParameters(byID: id)

        #expect(reference?.entityKey == "osm-1")
        #expect(reference?.nickname == "Coffee")
        #expect(parameters?.id == id)
        #expect(parameters?.location.entity?.lookupInformation == "osm-1")
    }

    @Test
    @MainActor
    func removingMarkerUpdatesDirectRoutes() async throws {
        installReferenceRuntimeIntegrations()
        let store = try makeReferenceStore()
        let reference = ReferenceEntity(
            id: "marker-1",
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
        try store.persistReference(reference)
        try store.persistRoute(
            Route(
                id: "route-1",
                name: "Commute",
                routeDescription: nil,
                waypoints: [RouteWaypoint(index: 0, markerId: "marker-1", importedReferenceEntity: nil)],
                firstWaypointLatitude: reference.latitude,
                firstWaypointLongitude: reference.longitude,
                isNew: false,
                createdDate: Date(timeIntervalSince1970: 0),
                lastUpdatedDate: Date(timeIntervalSince1970: 0),
                lastSelectedDate: Date(timeIntervalSince1970: 0),
                reversedRouteId: nil
            )
        )

        let service = GRDBReferenceStorageService(store: store, spatialRead: StubReferenceSpatialRead())
        try await service.removeReferenceEntity(id: "marker-1")

        let updatedRoute = try #require(try store.route(byID: "route-1"))
        #expect(updatedRoute.waypoints.isEmpty)
        #expect(try store.referenceEntity(byID: "marker-1") == nil)
    }

    @Test
    @MainActor
    func restoresCachedAddressesIntoDirectGRDBCache() async throws {
        installReferenceRuntimeIntegrations()
        let store = try makeReferenceStore()
        let mirror = GRDBSpatialCacheMaintenanceService(
            databaseURL: makeReferenceCacheDatabaseURL(),
            fallback: nil
        )
        let service = GRDBReferenceStorageService(
            store: store,
            mirror: mirror,
            spatialRead: StubReferenceSpatialRead()
        )
        let record = AddressCacheRecord(
            key: "address-1",
            lastSelectedDate: Date(timeIntervalSince1970: 10),
            name: "Space Needle",
            estimatedAddress: EstimatedAddressReadData(
                addressLine: "400 Broad St, Seattle, WA 98109",
                streetName: "Broad St",
                subThoroughfare: "400"
            ),
            coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493),
            centroidCoordinate: SSGeoCoordinate(latitude: 47.6206, longitude: -122.3492),
            searchString: "Space Needle Seattle"
        )

        try await service.restoreCachedAddresses([record])

        let restoredRecord = try #require(try mirror.mirroredCachedAddressRecords().first)
        #expect(restoredRecord.key == record.key)
        #expect(restoredRecord.estimatedAddress?.addressLine == record.estimatedAddress?.addressLine)
        #expect(restoredRecord.searchString == record.searchString)
    }
}

@MainActor
private func installReferenceRuntimeIntegrations() {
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
private func makeReferenceStore() throws -> GRDBUserDataStore {
    try GRDBUserDataStore(
        databaseURL: FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("sqlite"),
        realmUserDataLoader: { ([], []) }
    )
}

private func makeReferenceCacheDatabaseURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("sqlite")
}

@MainActor
private final class StubReferenceSpatialRead: SoundscapeIOSData.SpatialReadContract {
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

private struct TestPOI: POI, EntityParameterRepresentablePOI {
    let key: String
    let name: String
    let coordinate: SSGeoCoordinate

    var localizedName: String { name }
    var superCategory: String { SuperCategory.places.rawValue }
    var addressLine: String? { "Seattle" }
    var centroidCoordinate: SSGeoCoordinate { coordinate }
    var entityParametersForSerialization: EntityParameters? {
        EntityParameters(source: .osm, lookupInformation: key)
    }

    func contains(location: SSGeoCoordinate) -> Bool {
        location == coordinate
    }

    func closestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> SSGeoLocation {
        SSGeoLocation(coordinate: coordinate)
    }

    func distanceToClosestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> Double {
        SSGeoMath.distanceMeters(from: location.coordinate, to: coordinate)
    }

    func bearingToClosestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> Double {
        SSGeoMath.initialBearingDegrees(from: location.coordinate, to: coordinate)
    }
}
