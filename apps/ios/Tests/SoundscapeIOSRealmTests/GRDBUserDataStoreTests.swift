// Copyright (c) Soundscape Community Contributers.

import Foundation
import SSDataDomain
import SSGeo
import Testing

@testable import SoundscapeIOSRealm

struct GRDBUserDataStoreTests {
    @Test
    @MainActor
    func importsRealmUserDataIntoSingleGRDBStore() throws {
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
        let route = Route(
            id: "route-1",
            name: "Commute",
            routeDescription: "Work route",
            waypoints: [RouteWaypoint(index: 0, markerId: "marker-1", importedReferenceEntity: nil)],
            firstWaypointLatitude: 47.6205,
            firstWaypointLongitude: -122.3493,
            isNew: true,
            createdDate: Date(timeIntervalSince1970: 1),
            lastUpdatedDate: Date(timeIntervalSince1970: 2),
            lastSelectedDate: Date(timeIntervalSince1970: 3),
            reversedRouteId: nil
        )

        let store = try GRDBUserDataStore(
            databaseURL: makeDatabaseURL(),
            realmUserDataLoader: {
                (references: [reference], routes: [route])
            }
        )

        let imported = try store.importRealmUserDataIfNeeded()
        let importedReference = try #require(try store.referenceEntity(byID: "marker-1"))
        let importedRoute = try #require(try store.route(byID: "route-1"))

        #expect(imported == true)
        #expect(importedReference.entityKey == "poi-1")
        #expect(importedReference.nickname == "Coffee")
        #expect(importedRoute.name == "Commute")
        #expect(importedRoute.waypoints.map(\.markerId) == ["marker-1"])
    }

    @Test
    @MainActor
    func importIsIdempotent() throws {
        var loadCount = 0
        let store = try GRDBUserDataStore(
            databaseURL: makeDatabaseURL(),
            realmUserDataLoader: {
                loadCount += 1
                return (
                    references: [
                        ReferenceEntity(
                            id: "marker-1",
                            entityKey: nil,
                            lastUpdatedDate: nil,
                            lastSelectedDate: nil,
                            isNew: true,
                            isTemp: false,
                            coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493),
                            nickname: "Generic",
                            estimatedAddress: "Seattle",
                            annotation: nil
                        ),
                    ],
                    routes: []
                )
            }
        )

        let firstImport = try store.importRealmUserDataIfNeeded()
        let secondImport = try store.importRealmUserDataIfNeeded()
        let references = try store.referenceEntities()

        #expect(firstImport == true)
        #expect(secondImport == false)
        #expect(loadCount == 1)
        #expect(references.map(\.id) == ["marker-1"])
    }
}

private func makeDatabaseURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("sqlite")
}
