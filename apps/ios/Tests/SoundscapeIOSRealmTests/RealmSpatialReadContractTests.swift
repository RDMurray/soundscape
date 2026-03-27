// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import Testing

@testable import SoundscapeIOSRealm

struct RealmSpatialReadContractTests {
    @Test
    @MainActor
    func readsReferenceEntitiesFromDirectUserStoreWhenAvailable() async throws {
        let store = try makeSpatialReadStore()
        let contract = RealmSpatialReadContract(userDataStore: store)
        let reference = ReferenceEntity(
            id: "marker-1",
            entityKey: "poi-1",
            lastUpdatedDate: Date(timeIntervalSince1970: 20),
            lastSelectedDate: Date(timeIntervalSince1970: 10),
            isNew: false,
            isTemp: false,
            coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493),
            nickname: "Coffee",
            estimatedAddress: "Seattle",
            annotation: "Morning stop"
        )
        try store.persistReference(reference)

        let byID = try #require(await contract.referenceEntity(byID: "marker-1"))
        let byEntityKey = try #require(await contract.referenceEntity(byEntityKey: "poi-1"))
        let byCoordinate = try #require(await contract.referenceEntity(byCoordinate: reference.coordinate))
        let metadata = try #require(await contract.referenceMetadata(byEntityKey: "poi-1"))
        let allReferences = await contract.referenceEntities()

        #expect(byID.id == reference.id)
        #expect(byEntityKey.id == reference.id)
        #expect(byCoordinate.id == reference.id)
        #expect(metadata.id == reference.id)
        #expect(allReferences.map { $0.id } == [reference.id])
    }

    @Test
    @MainActor
    func readsNearbyReferencesAndGenericLocationsFromDirectUserStoreWhenAvailable() async throws {
        let store = try makeSpatialReadStore()
        let contract = RealmSpatialReadContract(userDataStore: store)
        let coordinate = SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493)
        let reference = ReferenceEntity(
            id: "marker-2",
            entityKey: nil,
            lastUpdatedDate: nil,
            lastSelectedDate: nil,
            isNew: false,
            isTemp: false,
            coordinate: coordinate,
            nickname: "Graph Marker",
            estimatedAddress: "Seattle",
            annotation: nil
        )
        try store.persistReference(reference)

        let nearby = await contract.referenceEntities(near: coordinate, rangeMeters: 50)
        let genericLocations = await contract.genericLocations(
            near: SSGeoLocation(coordinate: coordinate),
            rangeMeters: 50
        )

        #expect(nearby.map { $0.id }.contains(reference.id))
        #expect(genericLocations.map { $0.key }.contains(reference.id))
    }

    @Test
    @MainActor
    func readsRoutesFromDirectUserStoreWhenAvailable() async throws {
        let store = try makeSpatialReadStore()
        let contract = RealmSpatialReadContract(userDataStore: store)
        let route = Route(
            id: "route-1",
            name: "Morning Route",
            routeDescription: nil,
            waypoints: [RouteWaypoint(index: 0, markerId: "marker-1", importedReferenceEntity: nil)],
            firstWaypointLatitude: 47.6205,
            firstWaypointLongitude: -122.3493,
            isNew: false,
            createdDate: Date(timeIntervalSince1970: 1),
            lastUpdatedDate: Date(timeIntervalSince1970: 2),
            lastSelectedDate: Date(timeIntervalSince1970: 3),
            reversedRouteId: nil
        )
        try store.persistRoute(route)

        let allRoutes = await contract.routes()
        let byKey = try #require(await contract.route(byKey: route.id))
        let metadata = try #require(await contract.routeMetadata(byKey: route.id))
        let backupParameters = await contract.routeParametersForBackup()
        let containing = await contract.routes(containingMarkerID: "marker-1")

        #expect(allRoutes.map(\.id) == [route.id])
        #expect(byKey.id == route.id)
        #expect(metadata.id == route.id)
        #expect(backupParameters.map(\.id) == [route.id])
        #expect(containing.map(\.id) == [route.id])
    }

    @Test
    @MainActor
    func doesNotFallbackToRealmReferenceQueriesWhenDirectUserStoreIsPrepared() async throws {
        let store = try makeSpatialReadStore()
        let contract = RealmSpatialReadContract(userDataStore: store)
        let database = try RealmHelper.getDatabaseRealm()
        let coordinate = CLLocationCoordinate2D(latitude: 47.6205, longitude: -122.3493)
        let realmReference = RealmReferenceEntity(
            location: GenericLocation(lat: coordinate.latitude, lon: coordinate.longitude, name: "Legacy Marker"),
            name: "Legacy Marker",
            estimatedAddress: "Seattle",
            temp: false
        )

        try database.write {
            database.delete(database.objects(RealmReferenceEntity.self))
            database.add(realmReference, update: .modified)
        }

        let byID = await contract.referenceEntity(byID: realmReference.id)
        let nearby = await contract.referenceEntities(
            near: SSGeoCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude),
            rangeMeters: 50
        )
        let genericLocations = await contract.genericLocations(
            near: SSGeoLocation(coordinate: SSGeoCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)),
            rangeMeters: 50
        )

        #expect(byID == nil)
        #expect(nearby.isEmpty)
        #expect(genericLocations.isEmpty)

        try database.write {
            database.delete(database.objects(RealmReferenceEntity.self))
        }
    }

    @Test
    @MainActor
    func doesNotFallbackToRealmRouteReadsWhenDirectUserStoreIsPrepared() async throws {
        let store = try makeSpatialReadStore()
        let contract = RealmSpatialReadContract(userDataStore: store)
        let database = try RealmHelper.getDatabaseRealm()
        let legacyRoute = RealmRoute(
            route: Route(
                id: "legacy-route",
                name: "Legacy Route",
                routeDescription: nil,
                waypoints: [RouteWaypoint(index: 0, markerId: "legacy-marker", importedReferenceEntity: nil)],
                firstWaypointLatitude: 47.6205,
                firstWaypointLongitude: -122.3493,
                isNew: false,
                createdDate: Date(),
                lastUpdatedDate: Date(),
                lastSelectedDate: Date(),
                reversedRouteId: nil
            )
        )

        try database.write {
            database.delete(database.objects(RealmRoute.self))
            database.add(legacyRoute, update: .modified)
        }

        let routes = await contract.routes()
        let byKey = await contract.route(byKey: legacyRoute.id)
        let containing = await contract.routes(containingMarkerID: "legacy-marker")

        #expect(routes.isEmpty)
        #expect(byKey == nil)
        #expect(containing.isEmpty)

        try database.write {
            database.delete(database.objects(RealmRoute.self))
        }
    }

    @Test
    @MainActor
    func readsEstimatedAddressThroughDirectGRDBResolver() async throws {
        let store = try makeSpatialReadStore()
        let cacheService = GRDBSpatialCacheMaintenanceService(databaseURL: makeEstimatedAddressDatabaseURL(), fallback: nil)
        var reverseGeocodeCalls = 0
        let estimatedAddressService = GRDBEstimatedAddressService(
            cacheService: cacheService,
            reverseGeocode: { _ in
                reverseGeocodeCalls += 1
                return SSDataContracts.EstimatedAddressReadData(
                    addressLine: "400 Broad St, Seattle, WA 98109",
                    streetName: "Broad St",
                    subThoroughfare: "400"
                )
            }
        )
        let contract = RealmSpatialReadContract(
            userDataStore: store,
            estimatedAddressService: estimatedAddressService
        )
        let location = SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493))

        let firstAddress = await contract.estimatedAddress(near: location)
        let secondAddress = await contract.estimatedAddress(
            near: SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 47.62053, longitude: -122.34927))
        )

        #expect(firstAddress?.addressLine == "400 Broad St, Seattle, WA 98109")
        #expect(secondAddress?.addressLine == "400 Broad St, Seattle, WA 98109")
        #expect(reverseGeocodeCalls == 1)
    }
}

@MainActor
private func makeSpatialReadStore() throws -> GRDBUserDataStore {
    try GRDBUserDataStore(
        databaseURL: FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("sqlite"),
        realmUserDataLoader: { ([], []) }
    )
}

private func makeEstimatedAddressDatabaseURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("sqlite")
}
