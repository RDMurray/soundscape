// Copyright (c) Soundscape Community Contributers.

import Foundation
import SSDataContracts
import SSDataDomain
import SSGRDB
import SSGeo
import Testing

struct GRDBUserDataStoreTests {
    @Test
    func importsUserDataIntoSingleGRDBStore() throws {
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
            userDataLoader: {
                (references: [reference], routes: [route])
            }
        )

        let imported = try store.importUserDataIfNeeded()
        let importedReference = try #require(try store.referenceEntity(byID: "marker-1"))
        let importedRoute = try #require(try store.route(byID: "route-1"))

        #expect(imported == true)
        #expect(importedReference.entityKey == "poi-1")
        #expect(importedReference.nickname == "Coffee")
        #expect(importedRoute.name == "Commute")
        #expect(importedRoute.waypoints.map(\.markerId) == ["marker-1"])
    }

    @Test
    func importIsIdempotent() throws {
        var loadCount = 0
        let store = try GRDBUserDataStore(
            databaseURL: makeDatabaseURL(),
            userDataLoader: {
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

        let firstImport = try store.importUserDataIfNeeded()
        let secondImport = try store.importUserDataIfNeeded()
        let references = try store.referenceEntities()

        #expect(firstImport == true)
        #expect(secondImport == false)
        #expect(loadCount == 1)
        #expect(references.map(\.id) == ["marker-1"])
    }

    @Test
    @MainActor
    func buildsRouteAndMarkerParametersFromSharedGRDBHelpers() async throws {
        let store = try makeUserDataStore()
        let pointOfInterest = TestPOI(
            key: "poi-1",
            name: "Coffee Shop",
            coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493)
        )
        let reference = ReferenceEntity(
            id: "marker-1",
            entityKey: "poi-1",
            lastUpdatedDate: Date(timeIntervalSince1970: 20),
            lastSelectedDate: Date(timeIntervalSince1970: 10),
            isNew: false,
            isTemp: false,
            coordinate: pointOfInterest.coordinate,
            nickname: "Coffee",
            estimatedAddress: "Seattle",
            annotation: "Morning stop"
        )
        let route = Route(
            id: "route-1",
            name: "Commute",
            routeDescription: "Morning route",
            waypoints: [RouteWaypoint(index: 0, markerId: reference.id, importedReferenceEntity: nil)],
            firstWaypointLatitude: reference.latitude,
            firstWaypointLongitude: reference.longitude,
            isNew: false,
            createdDate: Date(timeIntervalSince1970: 1),
            lastUpdatedDate: Date(timeIntervalSince1970: 2),
            lastSelectedDate: Date(timeIntervalSince1970: 3),
            reversedRouteId: nil
        )

        try store.persistReference(reference)
        try store.persistRoute(route)

        let markerParameters = try #require(
            try await store.markerParameters(byID: reference.id) { key in
                key == pointOfInterest.key ? pointOfInterest : nil
            }
        )
        let routeParameters = try #require(
            try await store.routeParameters(byID: route.id, context: .backup) { markerID in
                try? await store.markerParameters(byID: markerID) { key in
                    key == pointOfInterest.key ? pointOfInterest : nil
                }
            }
        )

        #expect(markerParameters.id == reference.id)
        #expect(markerParameters.nickname == "Coffee")
        #expect(routeParameters.name == "Commute")
        #expect(routeParameters.waypoints.count == 1)
        #expect(routeParameters.waypoints.first?.marker?.id == reference.id)
    }

    @Test
    @MainActor
    func sortsRouteIDsByDistanceUsingSharedGRDBHelpers() async throws {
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

        let routeIDs = try await store.routeIDs(
            sortedBy: .distance,
            userLocation: SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493))
        ) { markerID, location in
            await store.distanceToClosestLocation(forMarkerID: markerID, from: location) { _ in nil }
        }

        #expect(routeIDs == ["route-near", "route-far"])
    }

    @Test
    func createsReversedRoutesFromSharedGRDBHelpers() throws {
        let store = try makeUserDataStore()
        try store.persistReference(
            ReferenceEntity(
                id: "marker-1",
                entityKey: nil,
                lastUpdatedDate: nil,
                lastSelectedDate: nil,
                isNew: false,
                isTemp: false,
                coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493),
                nickname: "Start",
                estimatedAddress: nil,
                annotation: nil
            )
        )
        try store.persistReference(
            ReferenceEntity(
                id: "marker-2",
                entityKey: nil,
                lastUpdatedDate: nil,
                lastSelectedDate: nil,
                isNew: false,
                isTemp: false,
                coordinate: SSGeoCoordinate(latitude: 47.6305, longitude: -122.3593),
                nickname: "End",
                estimatedAddress: nil,
                annotation: nil
            )
        )
        let route = Route(
            id: "route-1",
            name: "Commute",
            routeDescription: "Morning route",
            waypoints: [
                RouteWaypoint(index: 0, markerId: "marker-1", importedReferenceEntity: nil),
                RouteWaypoint(index: 1, markerId: "marker-2", importedReferenceEntity: nil),
            ],
            firstWaypointLatitude: 47.6205,
            firstWaypointLongitude: -122.3493,
            isNew: false,
            createdDate: Date(timeIntervalSince1970: 1),
            lastUpdatedDate: Date(timeIntervalSince1970: 2),
            lastSelectedDate: Date(timeIntervalSince1970: 3),
            reversedRouteId: nil
        )
        try store.persistRoute(route)

        let result = try #require(try store.createReversedRoute(from: route, baseName: "Commute Reverse"))

        switch result {
        case .existing:
            Issue.record("expected reversed route creation, not reuse")
        case .created(_, let linkedOriginalRoute, let linkedReversedRoute):
            #expect(linkedOriginalRoute.reversedRouteId == linkedReversedRoute.id)
            #expect(linkedReversedRoute.reversedRouteId == linkedOriginalRoute.id)
            #expect(linkedReversedRoute.waypoints.ordered.map(\.markerId) == ["marker-2", "marker-1"])
        }
    }
}

private func makeDatabaseURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("sqlite")
}

private func makeUserDataStore() throws -> GRDBUserDataStore {
    try GRDBUserDataStore(databaseURL: makeDatabaseURL(), userDataLoader: { ([], []) })
}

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
