// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataDomain
import SSGeo
import Testing

import SoundscapeIOSData
@testable import SoundscapeIOSRealm

struct GRDBSpatialGraphReadServiceTests {
    @Test
    @MainActor
    func readsGraphQueriesFromDirectStoreAndGRDBCache() async throws {
        let store = try makeGraphStore()
        let cacheService = GRDBSpatialCacheMaintenanceService(databaseURL: makeGraphCacheDatabaseURL())
        let service = makeGRDBStorageServiceTestSupport(
            store: store,
            cacheService: cacheService
        ).spatialGraphRead
        let markerCoordinate = SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493)
        let genericCoordinate = SSGeoCoordinate(latitude: 47.62055, longitude: -122.34925)
        let tile = VectorTile(coordinate: markerCoordinate, zoom: 16)

        try store.persistReference(
            ReferenceEntity(
                id: "marker-1",
                entityKey: "poi-marker",
                lastUpdatedDate: nil,
                lastSelectedDate: nil,
                isNew: false,
                isTemp: false,
                coordinate: markerCoordinate,
                nickname: "Saved Marker",
                estimatedAddress: "Seattle",
                annotation: nil
            )
        )
        try store.persistReference(
            ReferenceEntity(
                id: "generic-1",
                entityKey: nil,
                lastUpdatedDate: nil,
                lastSelectedDate: nil,
                isNew: false,
                isTemp: false,
                coordinate: genericCoordinate,
                nickname: "Open Space",
                estimatedAddress: nil,
                annotation: nil
            )
        )
        try cacheService.storeFetchedTile(
            tile,
            parsedData: sampleGraphTilePayload(),
            etag: "graph-read-service",
            superCategories: [.places: ["amenity", "cafe"]]
        )

        let pointOfInterest = try #require(await service.pointOfInterest(byKey: "ft2"))
        let road = try #require(await service.road(byKey: "ft1"))
        let roadCoordinates = try #require(await service.roadCoordinates(forKey: "ft1"))
        let intersections = await service.intersections(forRoadKey: "ft1")
        let intersection = try #require(intersections.first)
        let roads = await service.roads(forIntersectionKey: intersection.key)
        let markers = await service.markersNear(
            CLLocationCoordinate2D(latitude: markerCoordinate.latitude, longitude: markerCoordinate.longitude),
            range: 50
        )
        let snapshots = await service.tileSnapshots(
            around: CLLocation(latitude: markerCoordinate.latitude, longitude: markerCoordinate.longitude),
            radius: 50,
            zoomLevel: 16
        )
        let genericLocations = await service.genericLocations(
            near: CLLocation(latitude: genericCoordinate.latitude, longitude: genericCoordinate.longitude),
            range: 50
        )

        #expect(pointOfInterest.key == "ft2")
        #expect(road.key == "ft1")
        #expect(await service.roadType(forKey: "ft1") == "road")
        #expect(await service.roadIsRoundabout(forKey: "ft1") == false)
        #expect(roadCoordinates.count == 2)
        #expect(intersections.count == 1)
        #expect(intersection.roadKeys == ["ft1"])
        #expect(roads.map(\.key) == ["ft1"])
        #expect(markers.map { $0.id }.sorted() == ["generic-1", "marker-1"])
        #expect(snapshots.first?.pointsOfInterest.map(\.key) == ["ft2"])
        #expect((genericLocations.first as? GenericLocation)?.name == "Open Space")
    }
}

@MainActor
private func makeGraphStore() throws -> GRDBUserDataStore {
    try GRDBUserDataStore(
        databaseURL: FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("sqlite"),
        userDataLoader: { ([], []) }
    )
}

private func makeGraphCacheDatabaseURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("sqlite")
}

private func sampleGraphTilePayload() -> [String: Any] {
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
