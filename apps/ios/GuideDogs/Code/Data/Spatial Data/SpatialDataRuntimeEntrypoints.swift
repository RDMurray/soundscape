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
enum ReverseGeocoderLookup { }

@MainActor
enum SpatialPreviewSamples { }

@MainActor
enum SpatialPreviewEnvironment { }

@MainActor
enum SpatialDataTileEntityStore { }

@MainActor
enum SpatialDataTileStore { }

enum SpatialDataTileFetchStatus: Int {
    case missing
    case stale
    case current
}

@MainActor
extension Road {
    func intersection(atCoordinate coordinate: CLLocationCoordinate2D) -> Intersection? {
        intersections.first(where: { $0.coordinate == coordinate })
    }
}

extension SpatialSearchBootstrap {
    static func configureDefaults() {
        SpatialDataCacheRuntime.configureDefaults()
    }
}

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
enum RoadAdjacentDataStoreAdapter {
    static func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity] {
        SpatialDataCacheRuntime.markersNear(coordinate, range: range)
    }
}

@MainActor
extension SpatialDataTileEntityStore {
    static func pointOfInterestEntities(in tile: TileData) -> [GDASpatialDataResultEntity] {
        SpatialDataCacheRuntime.pointOfInterestEntities(in: tile)
    }

    static func roadEntities(in tile: TileData) -> [GDASpatialDataResultEntity] {
        SpatialDataCacheRuntime.roadEntities(in: tile)
    }

    static func intersectionEntities(in tile: TileData) -> [Intersection] {
        SpatialDataCacheRuntime.intersectionEntities(in: tile)
    }
}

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
        let statusCode = try SpatialDataCacheRuntime.tileFetchStatusCode(for: tile)
        guard let status = SpatialDataTileFetchStatus(rawValue: statusCode) else {
            preconditionFailure("Unexpected tile fetch status code: \(statusCode)")
        }

        return status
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
struct SpatialDataDestinationEntityStore: DestinationEntityStore {
    func destinationPOI(forReferenceID id: String) -> POI? {
        SpatialDataCacheRuntime.referenceEntityPOI(byID: id)
    }

    func destinationEntityKey(forReferenceID id: String) -> String? {
        SpatialDataCacheRuntime.referenceEntityKey(byID: id)
    }

    func destinationIsTemporary(forReferenceID id: String) -> Bool {
        SpatialDataCacheRuntime.referenceEntityIsTemporary(byID: id)
    }

    func destinationNickname(forReferenceID id: String) -> String? {
        SpatialDataCacheRuntime.referenceEntityNickname(byID: id)
    }

    func destinationEstimatedAddress(forReferenceID id: String) -> String? {
        SpatialDataCacheRuntime.referenceEntityEstimatedAddress(byID: id)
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
