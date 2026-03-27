// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import Testing

import SoundscapeIOSData
@testable import SoundscapeIOSRealm

struct RealmPointOfInterestStorageServiceTests {
    @Test
    @MainActor
    func readsMirrorBackedSelectionsWithoutContractWrapper() async throws {
        let maintenance = GRDBSpatialCacheMaintenanceService(databaseURL: makePOIServiceDatabaseURL(), fallback: nil)
        let service = RealmPointOfInterestStorageService(mirror: maintenance)
        let tile = VectorTile(tileX: 40, tileY: 41, zoom: 16)

        try maintenance.storeFetchedTile(
            tile,
            parsedData: pointOfInterestServiceSampleTilePayload(),
            etag: "etag-poi-service",
            superCategories: [.places: ["amenity", "cafe"]]
        )

        let pointOfInterest = try #require(await service.pointOfInterest(byKey: "ft2"))
        try await service.markPointOfInterestSelected(entityKey: "ft2")
        let recentSelections = await service.recentlySelectedPointsOfInterest()

        #expect(pointOfInterest.key == "ft2")
        #expect(recentSelections.map(\.key) == ["ft2"])
    }

    @Test
    @MainActor
    func materializesExistingOSMPointWithoutContractWrapper() async throws {
        let existingPOI = GenericLocation(lat: 47.6205, lon: -122.3493, name: "Existing Cafe")
        let service = RealmPointOfInterestStorageService(
            mirror: GRDBSpatialCacheMaintenanceService(databaseURL: makePOIServiceDatabaseURL(), fallback: nil),
            spatialRead: StubSpatialRead(existingPOIByKey: ["osm-existing": existingPOI])
        )
        let location = LocationParameters(
            name: "Existing Cafe",
            address: "Seattle",
            coordinate: CoordinateParameters(latitude: 47.6205, longitude: -122.3493),
            entity: EntityParameters(source: .osm, lookupInformation: "osm-existing")
        )

        let materialized = try await service.materializePointOfInterest(from: location)

        #expect(materialized.key == existingPOI.key)
        #expect((materialized as? GenericLocation)?.name == "Existing Cafe")
    }
}

@MainActor
private final class StubSpatialRead: SoundscapeIOSData.SpatialReadContract {
    private let existingPOIByKey: [String: POI]

    init(existingPOIByKey: [String: POI]) {
        self.existingPOIByKey = existingPOIByKey
    }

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
    func poi(byKey key: String) async -> POI? { existingPOIByKey[key] }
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

private func makePOIServiceDatabaseURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("sqlite")
}

private func pointOfInterestServiceSampleTilePayload() -> [String: Any] {
    [
        "features": [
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
