//
//  GRDBPointOfInterestStorageService.swift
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

@MainActor
public struct GRDBPointOfInterestStorageService {
    private let cacheReadService: GRDBSpatialCacheReadService
    private let cacheService: GRDBSpatialCacheMaintenanceService
    private let estimatedAddressService: GRDBEstimatedAddressService

    public init(
        cacheReadService: GRDBSpatialCacheReadService,
        cacheService: GRDBSpatialCacheMaintenanceService,
        estimatedAddressService: GRDBEstimatedAddressService
    ) {
        self.cacheReadService = cacheReadService
        self.cacheService = cacheService
        self.estimatedAddressService = estimatedAddressService
    }

    public func pointOfInterest(byKey key: String) async -> POI? {
        cacheReadService.resolvedPointOfInterest(byKey: key)
    }

    public func recentlySelectedPointsOfInterest() async -> [POI] {
        cacheReadService.recentlySelectedPointsOfInterest()
    }

    public func estimatedAddress(near location: SSGeoLocation) async -> EstimatedAddressReadData? {
        await estimatedAddressService.estimatedAddress(near: location)
    }

    public func markPointOfInterestSelected(entityKey: String) async throws {
        _ = try cacheService.persistPointOfInterestSelectionDate(forKey: entityKey)
    }

    public func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
        try await PointOfInterestMaterializer.materialize(
            from: location,
            resolvePointOfInterestByKey: { key in
                cacheReadService.resolvedPointOfInterest(byKey: key)
            }
        )
    }
}
