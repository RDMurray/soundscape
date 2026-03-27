// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import Testing

import SoundscapeIOSData
@testable import SoundscapeIOSRealm

struct RealmSpatialGraphReadServiceTests {
    @Test
    @MainActor
    func readsMirrorBackedGraphLookupsWithoutReadContractWrapper() async throws {
        let maintenance = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let graph = RealmSpatialGraphReadService(mirror: maintenance)
        let location = CLLocation(latitude: 47.6206, longitude: -122.3491)
        let tile = VectorTile.tileForLocation(location, zoom: 16)

        try maintenance.storeFetchedTile(
            tile,
            parsedData: sampleTilePayload(),
            etag: "etag-graph-service",
            superCategories: [.places: ["amenity", "cafe"]]
        )

        let pointOfInterest = try #require(await graph.pointOfInterest(byKey: "ft2"))
        let road = try #require(await graph.road(byKey: "ft1"))
        let roadType = await graph.roadType(forKey: "ft1")
        let isRoundabout = await graph.roadIsRoundabout(forKey: "ft1")
        let intersections = await graph.intersections(forRoadKey: "ft1")
        let intersection = try #require(intersections.first)
        let roads = await graph.roads(forIntersectionKey: intersection.key)
        let coordinates = try #require(await graph.roadCoordinates(forKey: "ft1"))
        let snapshots = await graph.tileSnapshots(around: location, radius: 30, zoomLevel: 16)
        let snapshot = try #require(snapshots.first)

        #expect(pointOfInterest.key == "ft2")
        #expect(road.key == "ft1")
        #expect(roadType == "road")
        #expect(isRoundabout == false)
        #expect(intersection.roadKeys == ["ft1"])
        #expect(roads.map(\.key) == ["ft1"])
        #expect(coordinates.count == 2)
        #expect(snapshot.tile.quadKey == tile.quadKey)
        #expect(snapshot.pointsOfInterest.map(\.key) == ["ft2"])
        #expect(snapshot.roads.map(\.key) == ["ft1"])
    }

    @Test
    @MainActor
    func readsReferenceProximityAndGenericLocationsWithoutSpatialDataCacheWrapper() async throws {
        let graph = RealmSpatialGraphReadService(mirror: GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil))
        let coordinate = CLLocationCoordinate2D(latitude: 47.6205, longitude: -122.3493)
        let location = GenericLocation(lat: coordinate.latitude, lon: coordinate.longitude, name: "Graph Marker")
        let database = try RealmHelper.getDatabaseRealm()

        try database.write {
            database.delete(database.objects(RealmReferenceEntity.self))
        }

        let marker = RealmReferenceEntity(location: location, name: "Graph Marker", estimatedAddress: "Seattle", temp: false)
        let markerID = marker.id
        try database.write {
            database.add(marker, update: .modified)
        }

        let markers = await graph.markersNear(coordinate, range: 50)
        let genericLocations = await graph.genericLocations(
            near: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude),
            range: 50
        )

        #expect(markers.map(\.id).contains(markerID))
        #expect(genericLocations.map(\.key).contains(markerID))

        try database.write {
            database.delete(database.objects(RealmReferenceEntity.self))
        }
    }

    @Test
    @MainActor
    func readsReferenceProximityAndGenericLocationsFromDirectUserStoreWhenAvailable() async throws {
        let store = try makeReferenceStore()
        let graph = RealmSpatialGraphReadService(
            mirror: GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil),
            userDataStore: store
        )
        let coordinate = SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493)
        let reference = ReferenceEntity(
            id: "grdb-marker-1",
            entityKey: nil,
            lastUpdatedDate: nil,
            lastSelectedDate: nil,
            isNew: false,
            isTemp: false,
            coordinate: coordinate,
            nickname: "GRDB Marker",
            estimatedAddress: "Seattle",
            annotation: nil
        )
        try store.persistReference(reference)

        let markers = await graph.markersNear(
            CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude),
            range: 50
        )
        let genericLocations = await graph.genericLocations(
            near: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude),
            range: 50
        )

        #expect(markers.map { $0.id }.contains(reference.id))
        #expect(genericLocations.map { $0.key }.contains(reference.id))
    }
}

private func makeDatabaseURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("sqlite")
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

private func sampleTilePayload() -> [String: Any] {
    [
        "features": [
            [
                "osm_ids": [1],
                "feature_type": "highway",
                "feature_value": "residential",
                "geometry": [
                    "type": "LineString",
                    "coordinates": [
                        [-122.3493, 47.6205],
                        [-122.3489, 47.6208],
                    ],
                ],
                "priority": 1,
                "properties": [
                    "name": "Pine Street",
                ],
            ],
            [
                "osm_ids": [1],
                "feature_type": "calculated",
                "feature_value": "gd_intersection",
                "geometry": [
                    "type": "Point",
                    "coordinates": [-122.3490, 47.6207],
                ],
                "priority": 1,
                "properties": [:],
            ],
            [
                "osm_ids": [2],
                "feature_type": "amenity",
                "feature_value": "cafe",
                "geometry": [
                    "type": "Point",
                    "coordinates": [-122.3491, 47.6206],
                ],
                "priority": 1,
                "properties": [
                    "name": "Tile Cafe",
                ],
            ],
        ],
    ]
}
