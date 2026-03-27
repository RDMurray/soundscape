//
//  RealmPointOfInterestStorageService.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import SSDataContracts
import SSGeo
import SoundscapeIOSData

@MainActor
public struct RealmPointOfInterestStorageService: PointOfInterestStorageService {
    private let mirror: GRDBSpatialCacheMaintenanceService
    private let spatialRead: any SpatialReadContract

    public init(mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()) {
        self.init(mirror: mirror, spatialRead: RealmSpatialReadContract())
    }

    init(
        mirror: GRDBSpatialCacheMaintenanceService,
        spatialRead: any SpatialReadContract
    ) {
        self.mirror = mirror
        self.spatialRead = spatialRead
    }

    public func pointOfInterest(byKey key: String) async -> POI? {
        mirror.resolvedPointOfInterest(byKey: key)
    }

    public func recentlySelectedPointsOfInterest() async -> [POI] {
        mirror.recentlySelectedPointsOfInterest()
    }

    public func estimatedAddress(near location: SSGeoLocation) async -> EstimatedAddressReadData? {
        await spatialRead.estimatedAddress(near: location)
    }

    public func markPointOfInterestSelected(entityKey: String) async throws {
        _ = try SpatialDataCache.persistPointOfInterestSelectionDate(forKey: entityKey, using: mirror)
    }

    public func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
        try await RealmPointOfInterestMaterializer.materialize(from: location, using: spatialRead)
    }
}
