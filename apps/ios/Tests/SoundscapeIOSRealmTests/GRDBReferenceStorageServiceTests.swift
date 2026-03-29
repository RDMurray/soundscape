// Copyright (c) Soundscape Community Contributers.

import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import Testing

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
        let services = makeGRDBStorageServiceTestSupport(
            store: store,
            cacheService: GRDBSpatialCacheMaintenanceService(databaseURL: makeIsolatedCacheDatabaseURL()),
            resolvePointOfInterestByKeyOverride: { key in
                key == "osm-1" ? poi : nil
            }
        )
        let service = services.referenceStorage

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

        let service = makeGRDBStorageServiceTestSupport(
            store: store,
            cacheService: GRDBSpatialCacheMaintenanceService(databaseURL: makeIsolatedCacheDatabaseURL())
        ).referenceStorage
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
        let mirror = GRDBSpatialCacheMaintenanceService(databaseURL: makeIsolatedCacheDatabaseURL())
        let service = makeGRDBStorageServiceTestSupport(
            store: store,
            cacheService: mirror
        ).referenceStorage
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

        let restoredRecord = try #require((await service.cachedAddressRecords()).first)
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
        userDataLoader: { ([], []) }
    )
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
