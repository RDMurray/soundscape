//
//  GRDBSpatialCacheReadService.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import CoreLocation
import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSData

public struct GRDBSpatialCacheReadService {
    private let cacheService: GRDBSpatialCacheMaintenanceService

    public init(databaseURL: URL? = nil) {
        self.init(cacheService: GRDBSpatialCacheMaintenanceService(databaseURL: databaseURL))
    }

    public init(cacheService: GRDBSpatialCacheMaintenanceService) {
        self.cacheService = cacheService
    }

    public func resolvedPointOfInterest(byKey key: String) -> POI? {
        cacheService.resolvedPointOfInterest(byKey: key)
    }

    public func resolvedIntersections(forRoadKey roadKey: String) -> [SoundscapeIOSData.Intersection] {
        cacheService.resolvedIntersections(forRoadKey: roadKey)
    }

    public func resolvedRoads(forIntersectionKey key: String) -> [Road] {
        cacheService.resolvedRoads(forIntersectionKey: key)
    }

    func recentlySelectedPointsOfInterest() -> [POI] {
        cacheService.recentlySelectedPointsOfInterest()
    }

    func resolvedRoad(byKey key: String) -> Road? {
        cacheService.resolvedRoad(byKey: key)
    }

    func resolvedRoadCoordinates(forKey key: String) -> [CLLocationCoordinate2D]? {
        cacheService.resolvedRoadCoordinates(forKey: key)
    }

    func resolvedRoadIsRoundabout(forKey key: String) -> Bool {
        cacheService.resolvedRoadIsRoundabout(forKey: key)
    }

    func resolvedRoadType(forKey key: String) -> String? {
        cacheService.resolvedRoadType(forKey: key)
    }

    func resolvedCachedAddressRecords() -> [AddressCacheRecord] {
        cacheService.resolvedCachedAddressRecords()
    }

    func resolvedTileSnapshots(for tiles: [VectorTile]) -> [SpatialDataTileSnapshot] {
        cacheService.resolvedTileSnapshots(for: tiles)
    }

    func cachedEstimatedAddress(
        near coordinate: SSGeoCoordinate,
        maxDistanceMeters: Double
    ) throws -> EstimatedAddressReadData? {
        try cacheService.cachedEstimatedAddress(near: coordinate, maxDistanceMeters: maxDistanceMeters)
    }
}
