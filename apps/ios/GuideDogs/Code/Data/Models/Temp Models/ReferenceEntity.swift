//
//  ReferenceEntity.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import CoreLocation
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSData
import SoundscapeIOSRealm

typealias GDASpatialDataResultEntity = SoundscapeIOSRealm.GDASpatialDataResultEntity
typealias Intersection = SoundscapeIOSRealm.Intersection
typealias TileData = SoundscapeIOSRealm.TileData
typealias ReferenceEntity = SSDataDomain.ReferenceEntity

@MainActor
enum SpatialDataAppRuntime {
    static func poi(by key: String?) -> POI? {
        SpatialDataCacheRuntime.poi(by: key)
    }

    static func intersection(by key: String?) -> Intersection? {
        SpatialDataCacheRuntime.intersection(by: key)
    }

    static func referenceEntity(byID id: String) -> ReferenceEntity? {
        SpatialDataCacheRuntime.referenceEntity(byID: id)
    }

    static func roadType(forKey key: String) -> String? {
        SpatialDataCacheRuntime.roadType(forKey: key)
    }

    static func roadIsRoundabout(forKey key: String) -> Bool {
        SpatialDataCacheRuntime.roadIsRoundabout(forKey: key)
    }

    static func intersections(forRoadKey key: String) -> [Intersection] {
        SpatialDataCacheRuntime.intersections(forRoadKey: key)
    }

    static func roadCoordinates(forKey key: String) -> [CLLocationCoordinate2D]? {
        SpatialDataCacheRuntime.roadCoordinates(forKey: key)
    }

    static func roads(forIntersectionKey key: String) -> [Road] {
        SpatialDataCacheRuntime.roads(forIntersectionKey: key)
    }

    static func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity] {
        SpatialDataCacheRuntime.markersNear(coordinate, range: range)
    }

    static func pointOfInterestEntities(in tile: TileData) -> [GDASpatialDataResultEntity] {
        SpatialDataCacheRuntime.pointOfInterestEntities(in: tile)
    }

    static func roadEntities(in tile: TileData) -> [Road] {
        SpatialDataCacheRuntime.roadEntities(in: tile)
    }

    static func intersectionEntities(in tile: TileData) -> [Intersection] {
        SpatialDataCacheRuntime.intersectionEntities(in: tile)
    }

    static func fetchEstimatedAddress(
        for location: CLLocation,
        completion: @escaping (SSDataContracts.EstimatedAddressReadData?) -> Void
    ) {
        SpatialDataCacheRuntime.fetchEstimatedAddress(for: location, completion: completion)
    }

    nonisolated static func cachedTileETag(for tile: VectorTile) throws -> String {
        try SpatialDataCacheRuntime.cachedTileETag(for: tile)
    }
}

@MainActor
extension ReferenceEntity {
    private var poi: POI? {
        guard let entityKey else {
            return nil
        }

        return SpatialDataAppRuntime.poi(by: entityKey)
    }

    var cachedAddressRecord: SSDataContracts.AddressCacheRecord? {
        poi?.addressCacheRecord
    }

    var name: String {
        nickname ?? getPOI().localizedName
    }

    var address: String {
        let estimated = estimatedAddress.map { GDLocalizedString("directions.near_name", $0) }
            ?? GDLocalizedString("directions.unknown_address")

        guard entityKey != nil else {
            return estimated
        }

        guard let entity = poi else {
            return estimatedAddress ?? GDLocalizedString("directions.unknown_address")
        }

        return entity.addressLine ?? estimated
    }

    var displayAddress: String {
        let localizedName = getPOI().localizedName

        if name != localizedName
            && !address.localizedCaseInsensitiveContains(localizedName)
            && cachedAddressRecord == nil {
            return "\(localizedName)\n\(address)"
        }

        return address
    }

    func distanceToClosestLocation(from location: CLLocation) -> CLLocationDistance {
        if let poi {
            return poi.distanceToClosestLocation(from: location)
        }

        return SSGeoMath.distanceMeters(from: coordinate, to: location.coordinate.ssGeoCoordinate)
    }

    func bearingToClosestLocation(from location: CLLocation) -> CLLocationDirection {
        if let poi {
            return poi.bearingToClosestLocation(from: location)
        }

        return SSGeoMath.initialBearingDegrees(from: location.coordinate.ssGeoCoordinate, to: coordinate)
    }

    func closestLocation(from location: CLLocation) -> CLLocation {
        if let poi {
            return poi.closestLocation(from: location, useEntranceIfAvailable: true)
        }

        return coordinate.clLocation
    }

    func getPOI() -> POI {
        poi ?? GenericLocation(ref: self)
    }
}

@MainActor
extension POI {
    var isGenericOSMPOI: Bool {
        (self as? GDASpatialDataResultEntity)?.isGenericPOI ?? false
    }

    var keyForTracking: String {
        if isGenericOSMPOI {
            return localizedName
        }

        return key
    }
}
