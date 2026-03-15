// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import SSDataContracts
import SSDataDomain
import SoundscapeIOSData

@MainActor
public enum SpatialSearchBootstrap { }

@MainActor
public enum ReverseGeocoderLookup { }

@MainActor
public enum RoadAdjacentDataStoreAdapter { }

@MainActor
public enum DestinationReferenceLookup { }

@MainActor
public enum IntersectionFactory { }

@MainActor
public enum SpatialDataTileEntityStore { }

@MainActor
public enum SpatialDataTileStore { }

public enum SpatialDataTileFetchStatus: Int {
    case missing
    case stale
    case current
}

public extension SpatialSearchBootstrap {
    static func configureDefaults() {
        SpatialDataCacheRuntime.configureDefaults()
    }
}

public extension ReverseGeocoderLookup {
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

public extension RoadAdjacentDataStoreAdapter {
    static func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity] {
        SpatialDataCacheRuntime.markersNear(coordinate, range: range)
    }
}

public extension DestinationReferenceLookup {
    static func poi(byID id: String) -> POI? {
        SpatialDataCacheRuntime.referenceEntityPOI(byID: id)
    }

    static func entityKey(byID id: String) -> String? {
        SpatialDataCacheRuntime.referenceEntityKey(byID: id)
    }

    static func isTemporary(byID id: String) -> Bool {
        SpatialDataCacheRuntime.referenceEntityIsTemporary(byID: id)
    }

    static func nickname(byID id: String) -> String? {
        SpatialDataCacheRuntime.referenceEntityNickname(byID: id)
    }

    static func estimatedAddress(byID id: String) -> String? {
        SpatialDataCacheRuntime.referenceEntityEstimatedAddress(byID: id)
    }
}

public extension IntersectionFactory {
    static func synthesized(key: String,
                            coordinate: CLLocationCoordinate2D,
                            roadIDs: [String]) -> Intersection {
        Intersection.synthesized(key: key, coordinate: coordinate, roadIDs: roadIDs)
    }
}

public extension SpatialDataTileEntityStore {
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

public extension SpatialDataTileStore {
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
