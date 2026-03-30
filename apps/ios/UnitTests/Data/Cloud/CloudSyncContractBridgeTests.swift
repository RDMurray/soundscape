//
//  CloudSyncContractBridgeTests.swift
//  UnitTests
//
//  Copyright (c) Soundscape Community Contributers.
//

import XCTest
import CoreLocation
import struct SSDataContracts.CoordinateParameters
import struct SSDataContracts.EntityParameters
import struct SSDataContracts.LocationParameters
import struct SSDataContracts.MarkerParameters
import struct SSDataContracts.RouteParameters
import struct SSDataContracts.RouteWaypointParameters
import SSDataDomain
import SSGeo
@testable import SoundscapeIOSRealm
@testable import Soundscape

@MainActor
final class CloudSyncContractBridgeTests: XCTestCase {
    override func setUp() {
        super.setUp()
        DataContractRegistry.configureWithRealmDefaults()
    }

    override func tearDown() {
        try? clearPersistedRoutesAndReferences()
        AppContext.shared.resetDataServicesForTesting()
        DataContractRegistry.resetForTesting()
        super.tearDown()
    }

    private final class TestCloudKeyValueStore: CloudKeyValueStore {
        var storage: [String: Any] = [:]

        override var allKeys: Set<String> {
            Set(storage.keys)
        }

        override func object(forKey key: String) -> Any? {
            storage[key]
        }

        override func set(object: Any?, forKey key: String) {
            storage[key] = object
        }

        override func removeObject(forKey key: String) {
            storage.removeValue(forKey: key)
        }

        override func synchronize() {
            // no-op for deterministic tests
        }
    }

    func testSyncReferenceEntitiesCompletionFiresExactlyOnce() {
        let store = TestCloudKeyValueStore()

        let completionExpectation = expectation(description: "completion")
        var completionCount = 0

        store.syncReferenceEntities(reason: .serverChanged) {
            completionCount += 1
            completionExpectation.fulfill()
        }

        wait(for: [completionExpectation], timeout: 2.0)
        XCTAssertEqual(completionCount, 1)
    }

    func testSyncRoutesInitialSyncExportsPersistedRoutes() async throws {
        let markerID = "route-export-marker-\(UUID().uuidString)"
        let routeID = "route-export-\(UUID().uuidString)"
        let markerCoordinate = makeUniqueCoordinate(baseLatitude: 47.6205, baseLongitude: -122.3493)
        _ = try createPersistedMarker(id: markerID, coordinate: markerCoordinate)
        let route = try createPersistedRoute(
            id: routeID,
            name: "Export Route",
            markerIDs: [markerID],
            lastUpdatedDate: Date(timeIntervalSince1970: 1_000)
        )

        let store = TestCloudKeyValueStore()
        await store.syncRoutesAsync(reason: .initialSync, changedKeys: nil)

        let routeKey = "routes.\(route.id)"
        let encoded = try XCTUnwrap(store.storage[routeKey] as? Data)
        let exported = try JSONDecoder().decode(RouteParameters.self, from: encoded)
        XCTAssertEqual(exported.id, route.id)
        XCTAssertEqual(exported.name, route.name)
    }

    func testSyncReferenceEntitiesInitialSyncExportsPersistedMarkers() async throws {
        let markerID = "marker-export-\(UUID().uuidString)"
        let markerCoordinate = makeUniqueCoordinate(baseLatitude: 47.6205, baseLongitude: -122.3493)
        _ = try createPersistedMarker(id: markerID, coordinate: markerCoordinate)

        let store = TestCloudKeyValueStore()
        await store.syncReferenceEntitiesAsync(reason: .initialSync, changedKeys: nil)

        let markerKey = "marker.\(markerID)"
        let encoded = try XCTUnwrap(store.storage[markerKey] as? Data)
        let exported = try JSONDecoder().decode(MarkerParameters.self, from: encoded)
        XCTAssertEqual(exported.id, markerID)
    }

    func testSyncRoutesChangedKeyImportPersistsRouteIntoUserStore() async throws {
        let markerID = "route-import-marker-\(UUID().uuidString)"
        let routeID = "route-import-\(UUID().uuidString)"
        let markerCoordinate = makeUniqueCoordinate(baseLatitude: 47.6205, baseLongitude: -122.3493)
        _ = try createPersistedMarker(id: markerID, coordinate: markerCoordinate)

        let store = TestCloudKeyValueStore()
        store.storage["routes.\(routeID)"] = makeRouteData(
            id: routeID,
            name: "Imported Route",
            lastUpdatedDate: Date(timeIntervalSince1970: 2_000),
            waypoints: [RouteWaypointParameters(index: 0, markerId: markerID, marker: nil)]
        )

        await store.syncRoutesAsync(reason: .serverChanged, changedKeys: ["routes.\(routeID)"])

        let importedRoute = try XCTUnwrap(try directStoreRoute(id: routeID))
        XCTAssertEqual(importedRoute.id, routeID)
        XCTAssertEqual(importedRoute.name, "Imported Route")
    }

    func testSyncRoutesChangedKeyImportHydratesFirstWaypointFromPersistedMarker() async throws {
        let markerID = "route-import-hydrate-marker-\(UUID().uuidString)"
        let routeID = "route-import-hydrate-\(UUID().uuidString)"
        let markerCoordinate = makeUniqueCoordinate(baseLatitude: 47.6205, baseLongitude: -122.3493)
        _ = try createPersistedMarker(id: markerID, coordinate: markerCoordinate)

        let store = TestCloudKeyValueStore()
        store.storage["routes.\(routeID)"] = makeRouteData(
            id: routeID,
            name: "Hydrated Route",
            lastUpdatedDate: Date(timeIntervalSince1970: 2_000),
            waypoints: [RouteWaypointParameters(index: 0, markerId: markerID, marker: nil)]
        )

        await store.syncRoutesAsync(reason: .serverChanged, changedKeys: ["routes.\(routeID)"])

        let importedRoute = try XCTUnwrap(try directStoreRoute(id: routeID))
        XCTAssertEqual(importedRoute.firstWaypointLatitude ?? 0, markerCoordinate.latitude, accuracy: 0.000_001)
        XCTAssertEqual(importedRoute.firstWaypointLongitude ?? 0, markerCoordinate.longitude, accuracy: 0.000_001)
    }

    func testSyncRoutesChangedKeyDoesNotOverwriteLocalRouteWhenTimestampsMatch() async throws {
        let markerID = "route-local-marker-\(UUID().uuidString)"
        let routeID = "route-local-\(UUID().uuidString)"
        let markerCoordinate = makeUniqueCoordinate(baseLatitude: 47.6205, baseLongitude: -122.3493)
        let timestamp = Date(timeIntervalSince1970: 1_000)
        _ = try createPersistedMarker(id: markerID, coordinate: markerCoordinate)
        _ = try createPersistedRoute(
            id: routeID,
            name: "Local Route",
            markerIDs: [markerID],
            lastUpdatedDate: timestamp
        )

        let store = TestCloudKeyValueStore()
        store.storage["routes.\(routeID)"] = makeRouteData(
            id: routeID,
            name: "Cloud Route",
            lastUpdatedDate: timestamp,
            waypoints: [RouteWaypointParameters(index: 0, markerId: markerID, marker: nil)]
        )

        await store.syncRoutesAsync(reason: .serverChanged, changedKeys: ["routes.\(routeID)"])

        let retainedRoute = try XCTUnwrap(try directStoreRoute(id: routeID))
        XCTAssertEqual(retainedRoute.name, "Local Route")
    }

    func testSyncRoutesIgnoresInvalidCloudData() async throws {
        let store = TestCloudKeyValueStore()
        store.storage["routes.invalid"] = Data("invalid-json".utf8)

        await store.syncRoutesAsync(reason: .serverChanged, changedKeys: ["routes.invalid"])

        let userDataStore = try RealmGRDBUserDataStore.openDefaultStore()
        XCTAssertTrue(try userDataStore.routes().isEmpty)
    }

    func testSyncReferenceEntitiesChangedKeyImportPersistsMarkerIntoUserStore() async throws {
        let markerID = "marker-import-\(UUID().uuidString)"

        let store = TestCloudKeyValueStore()
        store.storage["marker.\(markerID)"] = makeMarkerData(
            id: markerID,
            name: "Imported Marker",
            latitude: 47.62,
            longitude: -122.35,
            lastUpdatedDate: Date(timeIntervalSince1970: 2_000)
        )

        await store.syncReferenceEntitiesAsync(reason: .serverChanged, changedKeys: ["marker.\(markerID)"])

        let importedMarker = try XCTUnwrap(try directStoreReference(id: markerID))
        XCTAssertEqual(importedMarker.id, markerID)
        XCTAssertEqual(importedMarker.nickname, "Imported Marker")
    }

    private func makeRouteData(
        id: String,
        name: String,
        lastUpdatedDate: Date?,
        waypoints: [RouteWaypointParameters] = []
    ) -> Data {
        let routeParameters = RouteParameters(
            id: id,
            name: name,
            routeDescription: nil,
            waypoints: waypoints,
            createdDate: nil,
            lastUpdatedDate: lastUpdatedDate,
            lastSelectedDate: nil
        )

        do {
            return try JSONEncoder().encode(routeParameters)
        } catch {
            XCTFail("Failed to encode route parameters: \(error)")
            return Data()
        }
    }

    private func makeMarkerData(
        id: String,
        name: String,
        latitude: Double,
        longitude: Double,
        lastUpdatedDate: Date?
    ) -> Data {
        struct MarkerPayload: Encodable {
            struct LocationPayload: Encodable {
                struct CoordinatePayload: Encodable {
                    let latitude: Double
                    let longitude: Double
                }

                let name: String
                let address: String?
                let coordinate: CoordinatePayload
                let entity: EntityParameters?
            }

            let id: String
            let nickname: String?
            let annotation: String?
            let estimatedAddress: String?
            let lastUpdatedDate: Date?
            let location: LocationPayload
        }

        let payload = MarkerPayload(
            id: id,
            nickname: name,
            annotation: nil,
            estimatedAddress: nil,
            lastUpdatedDate: lastUpdatedDate,
            location: MarkerPayload.LocationPayload(
                name: name,
                address: nil,
                coordinate: MarkerPayload.LocationPayload.CoordinatePayload(latitude: latitude, longitude: longitude),
                entity: nil
            )
        )

        do {
            return try JSONEncoder().encode(payload)
        } catch {
            XCTFail("Failed to encode marker parameters: \(error)")
            return Data()
        }
    }

    private func createPersistedRoute(
        id: String,
        name: String,
        markerIDs: [String],
        lastUpdatedDate: Date?
    ) throws -> Route {
        let waypoints = markerIDs.enumerated().map { index, markerID in
            RouteWaypoint(index: index, markerId: markerID, importedReferenceEntity: nil)
        }
        var route = Route(
            name: name,
            routeDescription: nil,
            waypoints: waypoints,
            firstWaypointLatitude: nil,
            firstWaypointLongitude: nil,
            isNew: false,
            createdDate: Date(),
            lastUpdatedDate: lastUpdatedDate ?? Date(),
            lastSelectedDate: lastUpdatedDate ?? Date(),
            reversedRouteId: nil
        )
        route.id = id

        let database = try RealmHelper.getDatabaseRealm()
        try database.write {
            database.add(route.realmObject, update: .modified)
        }

        let store = try RealmGRDBUserDataStore.openDefaultStore()
        try store.persistRoute(route)
        return route
    }

    private func createPersistedMarker(id: String, coordinate: CLLocationCoordinate2D) throws -> RealmReferenceEntity {
        let marker = RealmReferenceEntity(coordinate: coordinate, entityKey: nil, name: "Marker \(id)")
        marker.id = id
        marker.lastUpdatedDate = Date()
        marker.isTemp = false

        let database = try RealmHelper.getDatabaseRealm()
        try database.write {
            database.add(marker, update: .modified)
        }

        let store = try RealmGRDBUserDataStore.openDefaultStore()
        try store.persistReference(
            ReferenceEntity(
                id: id,
                entityKey: nil,
                lastUpdatedDate: marker.lastUpdatedDate,
                lastSelectedDate: marker.lastSelectedDate,
                isNew: marker.isNew,
                isTemp: marker.isTemp,
                coordinate: SSGeoCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude),
                nickname: marker.nickname,
                estimatedAddress: marker.estimatedAddress,
                annotation: marker.annotation
            )
        )

        return marker
    }

    private func directStoreRoute(id: String) throws -> Route? {
        try RealmGRDBUserDataStore.openDefaultStore().route(byID: id)
    }

    private func directStoreReference(id: String) throws -> ReferenceEntity? {
        try RealmGRDBUserDataStore.openDefaultStore().referenceEntity(byID: id)
    }

    private func clearPersistedRoutesAndReferences() throws {
        let database = try RealmHelper.getDatabaseRealm()
        let routes = database.objects(RealmRoute.self)
        let references = database.objects(RealmReferenceEntity.self)

        if !routes.isEmpty || !references.isEmpty {
            try database.write {
                if !routes.isEmpty {
                    database.delete(routes)
                }
                if !references.isEmpty {
                    database.delete(references)
                }
            }
        }

        let store = try RealmGRDBUserDataStore.openDefaultStore()
        for route in try store.routes() {
            _ = try store.deleteRoute(id: route.id)
        }
        for reference in try store.referenceEntities() {
            _ = try store.deleteReference(id: reference.id)
        }
    }

    private func makeUniqueCoordinate(baseLatitude: Double, baseLongitude: Double) -> CLLocationCoordinate2D {
        let offset = Double(abs(UUID().uuidString.hashValue % 1_000)) / 1_000_000.0
        return CLLocationCoordinate2D(latitude: baseLatitude + offset, longitude: baseLongitude - offset)
    }
}
