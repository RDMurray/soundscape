// Copyright (c) Soundscape Community Contributers.

import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import Testing

import SoundscapeIOSData
@testable import SoundscapeIOSRealm

struct RealmSpatialWriteContractTests {
    @Test
    @MainActor
    func restoresCachedAddressesIntoDirectGRDBCache() async throws {
        let cacheService = GRDBSpatialCacheMaintenanceService(
            databaseURL: makeRealmSpatialWriteDatabaseURL(),
            fallback: nil
        )
        let contract = RealmSpatialMaintenanceWriteContract(
            spatialRead: StubRealmSpatialWriteReadContract() as any SoundscapeIOSData.SpatialReadContract,
            cacheService: cacheService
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

        try await contract.restoreCachedAddresses([record])

        let restoredRecord = try #require(try cacheService.mirroredCachedAddressRecords().first)
        #expect(restoredRecord.key == record.key)
        #expect(restoredRecord.estimatedAddress?.addressLine == record.estimatedAddress?.addressLine)
        #expect(restoredRecord.searchString == record.searchString)
    }
}

@MainActor
private final class StubRealmSpatialWriteReadContract: SoundscapeIOSData.SpatialReadContract {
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
    func poi(byKey key: String) async -> POI? { nil }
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

private func makeRealmSpatialWriteDatabaseURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("sqlite")
}
