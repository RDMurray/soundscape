// Copyright (c) Soundscape Community Contributers.

import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import Testing

import SoundscapeIOSData
@testable import SoundscapeIOSRealm

struct GRDBPointOfInterestStorageServiceTests {
    @Test
    @MainActor
    func readsMirroredPointOfInterestByKey() async throws {
        let cacheService = GRDBSpatialCacheMaintenanceService(databaseURL: makePointOfInterestDatabaseURL())
        let cacheReadService = GRDBSpatialCacheReadService(cacheService: cacheService)
        try cacheService.storeFetchedTile(
            VectorTile(tileX: 18, tileY: 19, zoom: 16),
            parsedData: samplePointOfInterestTilePayload(),
            etag: "poi-service-read",
            superCategories: [.places: ["amenity", "cafe"]]
        )
        let service = makePointOfInterestStorageService(
            cacheReadService: cacheReadService,
            cacheService: cacheService
        )

        let pointOfInterest = try #require(await service.pointOfInterest(byKey: "ft2"))

        #expect(pointOfInterest.key == "ft2")
    }

    @Test
    @MainActor
    func marksPointOfInterestSelectedInMirrorBackedRecents() async throws {
        let cacheService = GRDBSpatialCacheMaintenanceService(databaseURL: makePointOfInterestDatabaseURL())
        let cacheReadService = GRDBSpatialCacheReadService(cacheService: cacheService)
        try cacheService.storeFetchedTile(
            VectorTile(tileX: 20, tileY: 21, zoom: 16),
            parsedData: samplePointOfInterestTilePayload(),
            etag: "poi-service-selection",
            superCategories: [.places: ["amenity", "cafe"]]
        )
        let service = makePointOfInterestStorageService(
            cacheReadService: cacheReadService,
            cacheService: cacheService
        )

        try await service.markPointOfInterestSelected(entityKey: "ft2")
        let recentPointsOfInterest = await service.recentlySelectedPointsOfInterest()

        #expect(recentPointsOfInterest.map(\.key) == ["ft2"])
    }

    @Test
    @MainActor
    func materializesExistingMirroredPointOfInterestWithoutContractBridge() async throws {
        let cacheService = GRDBSpatialCacheMaintenanceService(databaseURL: makePointOfInterestDatabaseURL())
        let cacheReadService = GRDBSpatialCacheReadService(cacheService: cacheService)
        try cacheService.storeFetchedTile(
            VectorTile(tileX: 22, tileY: 23, zoom: 16),
            parsedData: samplePointOfInterestTilePayload(),
            etag: "poi-service-materialize",
            superCategories: [.places: ["amenity", "cafe"]]
        )
        let service = makePointOfInterestStorageService(
            cacheReadService: cacheReadService,
            cacheService: cacheService
        )
        let location = LocationParameters(
            name: "Tile Cafe",
            address: nil,
            coordinate: CoordinateParameters(latitude: 47.6206, longitude: -122.3491),
            entity: EntityParameters(source: .osm, lookupInformation: "ft2")
        )

        let pointOfInterest = try await service.materializePointOfInterest(from: location)

        #expect(pointOfInterest.key == "ft2")
    }

    @Test
    @MainActor
    func materializesMissingOSMPointOfInterestWithoutWritingRealmCacheFallback() async throws {
        let cacheService = GRDBSpatialCacheMaintenanceService(databaseURL: makePointOfInterestDatabaseURL())
        let cacheReadService = GRDBSpatialCacheReadService(cacheService: cacheService)
        let service = makePointOfInterestStorageService(
            cacheReadService: cacheReadService,
            cacheService: cacheService
        )
        let location = LocationParameters(
            name: "Imported Cafe",
            address: "Seattle",
            coordinate: CoordinateParameters(latitude: 47.6206, longitude: -122.3491),
            entity: EntityParameters(source: .osm, lookupInformation: "missing-ft2")
        )

        let pointOfInterest = try await service.materializePointOfInterest(from: location)
        let cachedLookup = await service.pointOfInterest(byKey: "missing-ft2")

        #expect(pointOfInterest.key == "missing-ft2")
        #expect(pointOfInterest.localizedName == "Imported Cafe")
        #expect(pointOfInterest.addressLine == "Seattle")
        #expect(cachedLookup == nil)
    }

    @Test
    @MainActor
    func readsEstimatedAddressFromGRDBCacheWithoutReverseGeocoding() async throws {
        let cacheService = GRDBSpatialCacheMaintenanceService(databaseURL: makePointOfInterestDatabaseURL())
        let cacheReadService = GRDBSpatialCacheReadService(cacheService: cacheService)
        try cacheService.storeEstimatedAddress(
            EstimatedAddressReadData(
                addressLine: "400 Broad St, Seattle, WA 98109",
                streetName: "Broad St",
                subThoroughfare: "400"
            ),
            near: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493)
        )
        var reverseGeocodeCalls = 0
        let estimatedAddressService = GRDBEstimatedAddressService(
            cacheReadService: cacheReadService,
            cacheService: cacheService,
            reverseGeocode: { _ in
                reverseGeocodeCalls += 1
                return nil
            }
        )
        let service = GRDBPointOfInterestStorageService(
            cacheReadService: cacheReadService,
            cacheService: cacheService,
            estimatedAddressService: estimatedAddressService
        )

        let estimatedAddress = await service.estimatedAddress(
            near: SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 47.62055, longitude: -122.34931))
        )

        #expect(estimatedAddress?.addressLine == "400 Broad St, Seattle, WA 98109")
        #expect(estimatedAddress?.streetName == "Broad St")
        #expect(estimatedAddress?.subThoroughfare == "400")
        #expect(reverseGeocodeCalls == 0)
    }

    @Test
    @MainActor
    func cachesReverseGeocodedEstimatedAddressInGRDBAfterCacheMiss() async throws {
        let cacheService = GRDBSpatialCacheMaintenanceService(databaseURL: makePointOfInterestDatabaseURL())
        let cacheReadService = GRDBSpatialCacheReadService(cacheService: cacheService)
        var reverseGeocodeCalls = 0
        let estimatedAddressService = GRDBEstimatedAddressService(
            cacheReadService: cacheReadService,
            cacheService: cacheService,
            reverseGeocode: { _ in
                reverseGeocodeCalls += 1
                return EstimatedAddressReadData(
                    addressLine: "400 Broad St, Seattle, WA 98109",
                    streetName: "Broad St",
                    subThoroughfare: "400"
                )
            }
        )
        let service = GRDBPointOfInterestStorageService(
            cacheReadService: cacheReadService,
            cacheService: cacheService,
            estimatedAddressService: estimatedAddressService
        )
        let location = SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493))

        let firstAddress = await service.estimatedAddress(near: location)
        let secondAddress = await service.estimatedAddress(
            near: SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 47.62054, longitude: -122.34928))
        )

        #expect(firstAddress?.addressLine == "400 Broad St, Seattle, WA 98109")
        #expect(secondAddress?.addressLine == "400 Broad St, Seattle, WA 98109")
        #expect(reverseGeocodeCalls == 1)
    }
}

private func makePointOfInterestDatabaseURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("sqlite")
}

private func samplePointOfInterestTilePayload() -> [String: Any] {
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

@MainActor
private func makePointOfInterestStorageService(
    cacheReadService: GRDBSpatialCacheReadService,
    cacheService: GRDBSpatialCacheMaintenanceService
) -> GRDBPointOfInterestStorageService {
    let estimatedAddressService = GRDBEstimatedAddressService(
        cacheReadService: cacheReadService,
        cacheService: cacheService,
        reverseGeocode: GRDBEstimatedAddressService.liveReverseGeocode
    )

    return GRDBPointOfInterestStorageService(
        cacheReadService: cacheReadService,
        cacheService: cacheService,
        estimatedAddressService: estimatedAddressService
    )
}
