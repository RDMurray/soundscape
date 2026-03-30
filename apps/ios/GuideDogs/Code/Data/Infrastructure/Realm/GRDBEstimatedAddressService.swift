//
//  GRDBEstimatedAddressService.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import CoreLocation
import Foundation
import SSDataContracts
import SSGeo

@MainActor
public struct GRDBEstimatedAddressService {
    private static let cacheReuseDistanceMeters = 25.0

    private let cacheReadService: GRDBSpatialCacheReadService
    private let cacheService: GRDBSpatialCacheMaintenanceService
    private let reverseGeocode: (CLLocation) async -> EstimatedAddressReadData?

    public init(
        cacheReadService: GRDBSpatialCacheReadService,
        cacheService: GRDBSpatialCacheMaintenanceService,
        reverseGeocode: @escaping (CLLocation) async -> EstimatedAddressReadData?
    ) {
        self.cacheReadService = cacheReadService
        self.cacheService = cacheService
        self.reverseGeocode = reverseGeocode
    }

    public func estimatedAddress(near location: SSGeoLocation) async -> EstimatedAddressReadData? {
        if let cachedAddress = try? cacheReadService.cachedEstimatedAddress(
            near: location.coordinate,
            maxDistanceMeters: Self.cacheReuseDistanceMeters
        ) {
            return cachedAddress
        }

        guard let estimatedAddress = await reverseGeocode(location.clLocation) else {
            return nil
        }

        do {
            try cacheService.storeEstimatedAddress(estimatedAddress, near: location.coordinate)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to store GRDB estimated address: \(error)")
        }

        return estimatedAddress
    }
}

extension GRDBEstimatedAddressService {
    public static func liveReverseGeocode(_ location: CLLocation) async -> EstimatedAddressReadData? {
        let geocoder = Geocoder(geocoder: CLGeocoder())
        return await withCheckedContinuation { continuation in
            geocoder.geocodeLocation(location: location) { results in
                continuation.resume(returning: results?.first?.estimatedAddressReadData)
            }
        }
    }
}
