//
//  SpatialDataRuntimeEntrypoints.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import CoreLocation
import SSDataContracts
import SSDataDomain
import SoundscapeIOSData
import SoundscapeIOSRealm

@MainActor
enum SpatialSearchBootstrap { }

@MainActor
extension SpatialSearchBootstrap {
    static func configureDefaults() {
        SpatialDataCacheRuntime.configureDefaults()
    }
}

@MainActor
enum ReverseGeocoderLookup { }

@MainActor
extension ReverseGeocoderLookup {
    static func road(by key: String?) -> Road? {
        SpatialDataCacheRuntime.poi(by: key) as? Road
    }

    static func poi(by key: String?) -> POI? {
        SpatialDataCacheRuntime.poi(by: key)
    }

    static func intersection(by key: String?) -> Intersection? {
        SpatialDataCacheRuntime.intersection(by: key)
    }

    static func fetchEstimatedAddress(for location: CLLocation, completion: @escaping (EstimatedAddressReadData?) -> Void) {
        SpatialDataCacheRuntime.fetchEstimatedAddress(for: location, completion: completion)
    }
}

@MainActor
enum RoadAdjacentDataStoreAdapter { }

@MainActor
extension RoadAdjacentDataStoreAdapter {
    static func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity] {
        SpatialDataCacheRuntime.markersNear(coordinate, range: range)
    }
}

@MainActor
enum DestinationReferenceLookup { }

@MainActor
extension DestinationReferenceLookup {
    private static func referenceEntityData(byID id: String) -> SpatialDataCacheRuntime.ReferenceEntityData? {
        SpatialDataCacheRuntime.referenceEntityData(byID: id)
    }

    static func poi(byID id: String) -> POI? {
        referenceEntityData(byID: id)?.poi
    }

    static func entityKey(byID id: String) -> String? {
        referenceEntityData(byID: id)?.entityKey
    }

    static func isTemporary(byID id: String) -> Bool {
        referenceEntityData(byID: id)?.isTemporary ?? false
    }

    static func nickname(byID id: String) -> String? {
        referenceEntityData(byID: id)?.nickname
    }

    static func estimatedAddress(byID id: String) -> String? {
        referenceEntityData(byID: id)?.estimatedAddress
    }
}

@MainActor
enum IntersectionFactory { }

@MainActor
extension IntersectionFactory {
    static func synthesized(key: String,
                            coordinate: CLLocationCoordinate2D,
                            roadIDs: [String]) -> Intersection {
        Intersection.synthesized(key: key, coordinate: coordinate, roadIDs: roadIDs)
    }
}

@MainActor
enum SpatialDataTileEntityStore { }

@MainActor
extension SpatialDataTileEntityStore {
    private static func tileEntityData(in tile: TileData) -> SpatialDataCacheRuntime.TileEntities {
        SpatialDataCacheRuntime.tileEntityData(in: tile)
    }

    static func pointOfInterestEntities(in tile: TileData) -> [GDASpatialDataResultEntity] {
        tileEntityData(in: tile).pointOfInterestEntities
    }

    static func roadEntities(in tile: TileData) -> [GDASpatialDataResultEntity] {
        tileEntityData(in: tile).roadEntities
    }

    static func intersectionEntities(in tile: TileData) -> [Intersection] {
        tileEntityData(in: tile).intersectionEntities
    }
}

enum SpatialDataTileFetchStatus: Int {
    case missing
    case stale
    case current
}

@MainActor
enum SpatialDataTileStore { }

@MainActor
extension SpatialDataTileStore {
    static func clearCacheFiles() -> Bool {
        SpatialDataCacheRuntime.clearCacheFiles()
    }

    static func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity] {
        SpatialDataCacheRuntime.markersNear(coordinate, range: range)
    }

    static func trackedTiles(at zoomLevel: UInt,
                             destinationCoordinate: CLLocationCoordinate2D? = nil) -> Set<VectorTile> {
        SpatialDataCacheRuntime.trackedTiles(at: zoomLevel, destinationCoordinate: destinationCoordinate)
    }

    static func tileData(around location: CLLocation,
                         radius: CLLocationDistance,
                         zoomLevel: UInt) -> [TileData] {
        SpatialDataCacheRuntime.tileData(around: location, radius: radius, zoomLevel: zoomLevel)
    }

    static func genericLocations(near location: CLLocation,
                                 range: CLLocationDistance?) -> [POI] {
        SpatialDataCacheRuntime.genericLocations(near: location, range: range)
    }

    nonisolated static func cachedTileETag(for tile: VectorTile) throws -> String {
        try SpatialDataCacheRuntime.cachedTileETag(for: tile)
    }

    static func tileFetchStatus(for tile: VectorTile) throws -> SpatialDataTileFetchStatus {
        let status = try SpatialDataCacheRuntime.tileFetchStatus(for: tile)
        guard let runtimeStatus = SpatialDataTileFetchStatus(rawValue: status.rawValue) else {
            preconditionFailure("Unexpected tile fetch status: \(status)")
        }

        return runtimeStatus
    }

    static func storeFetchedTile(_ tile: VectorTile,
                                 parsedData json: [String: Any],
                                 etag: String,
                                 superCategories: SuperCategories) throws {
        try SpatialDataCacheRuntime.storeFetchedTile(tile,
                                                     parsedData: json,
                                                     etag: etag,
                                                     superCategories: superCategories)
    }

    static func refreshCachedTile(_ tile: VectorTile) throws {
        try SpatialDataCacheRuntime.refreshCachedTile(tile)
    }

    static func expireCachedTiles() throws {
        try SpatialDataCacheRuntime.expireCachedTiles()
    }
}

@MainActor
enum SpatialPreviewSamples { }

@MainActor
enum SpatialPreviewEnvironment { }

@MainActor
extension Road {
    func intersection(atCoordinate coordinate: CLLocationCoordinate2D) -> Intersection? {
        intersections.first(where: { $0.coordinate == coordinate })
    }
}

@MainActor
struct SpatialDataDestinationEntityStore: DestinationEntityStore {
    func destinationPOI(forReferenceID id: String) -> POI? {
        DestinationReferenceLookup.poi(byID: id)
    }

    func destinationEntityKey(forReferenceID id: String) -> String? {
        DestinationReferenceLookup.entityKey(byID: id)
    }

    func destinationIsTemporary(forReferenceID id: String) -> Bool {
        DestinationReferenceLookup.isTemporary(byID: id)
    }

    func destinationNickname(forReferenceID id: String) -> String? {
        DestinationReferenceLookup.nickname(byID: id)
    }

    func destinationEstimatedAddress(forReferenceID id: String) -> String? {
        DestinationReferenceLookup.estimatedAddress(byID: id)
    }

    func markReferenceEntitySelected(forReferenceID id: String) async throws {
        try await DataContractRegistry.spatialData.markReferenceEntitySelected(id: id)
    }

    func setReferenceEntityTemporary(forReferenceID id: String, temporary: Bool) async throws {
        try await DataContractRegistry.spatialData.setReferenceEntityTemporary(id: id, temporary: temporary)
    }

    func referenceEntityID(forGenericLocation location: GenericLocation) async -> String? {
        await DataContractRegistry.spatialData.referenceEntity(byGenericLocation: location)?.id
    }

    func referenceEntityID(forEntityKey key: String) async -> String? {
        await DataContractRegistry.spatialData.referenceEntity(byEntityKey: key)?.id
    }

    func addTemporaryReferenceEntity(location: GenericLocation, estimatedAddress: String?) async throws -> String {
        try await DataContractRegistry.spatialData.addTemporaryReferenceEntity(location: location,
                                                                               nickname: nil,
                                                                               estimatedAddress: estimatedAddress)
    }

    func addTemporaryReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?) async throws -> String {
        try await DataContractRegistry.spatialData.addTemporaryReferenceEntity(location: location,
                                                                               nickname: nickname,
                                                                               estimatedAddress: estimatedAddress)
    }

    func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String {
        try await DataContractRegistry.spatialData.addTemporaryReferenceEntity(entityKey: entityKey,
                                                                               estimatedAddress: estimatedAddress)
    }

    func removeAllTemporaryReferenceEntities() async throws {
        try await DataContractRegistry.spatialData.removeTemporaryReferenceEntities()
    }
}
