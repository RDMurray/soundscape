//
//  GRDBPointOfInterestStorageService.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSData

@MainActor
public struct GRDBPointOfInterestStorageService: PointOfInterestStorageService {
    private let cacheService: GRDBSpatialCacheMaintenanceService

    public init(cacheService: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()) {
        self.cacheService = cacheService
    }

    public func pointOfInterest(byKey key: String) async -> POI? {
        cacheService.resolvedPointOfInterest(byKey: key)
    }

    public func recentlySelectedPointsOfInterest() async -> [POI] {
        cacheService.recentlySelectedPointsOfInterest()
    }

    public func estimatedAddress(near location: SSGeoLocation) async -> EstimatedAddressReadData? {
        await withCheckedContinuation { continuation in
            SpatialDataCache.fetchEstimatedAddress(location: location.clLocation) { address in
                continuation.resume(returning: address.map {
                    EstimatedAddressReadData(addressLine: $0.addressLine,
                                             streetName: $0.streetName,
                                             subThoroughfare: $0.subThoroughfare)
                })
            }
        }
    }

    public func markPointOfInterestSelected(entityKey: String) async throws {
        _ = try cacheService.persistPointOfInterestSelectionDate(forKey: entityKey)
    }

    public func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
        if let entity = location.entity {
            switch entity.source {
            case .osm:
                if let existingPOI = cacheService.resolvedPointOfInterest(byKey: entity.lookupInformation) {
                    return existingPOI
                }

                return try GDASpatialDataResultEntity.addOrUpdateSpatialCacheEntity(
                    id: entity.lookupInformation,
                    parameters: location
                )
            }
        }

        return GenericLocation(lat: location.coordinate.latitude,
                               lon: location.coordinate.longitude,
                               name: location.name)
    }
}
