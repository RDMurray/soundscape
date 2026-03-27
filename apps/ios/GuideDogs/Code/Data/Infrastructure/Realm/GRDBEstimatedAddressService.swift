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

    private let cacheService: GRDBSpatialCacheMaintenanceService
    private let reverseGeocode: (CLLocation) async -> EstimatedAddressReadData?

    public init(cacheService: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()) {
        self.init(cacheService: cacheService, reverseGeocode: GRDBEstimatedAddressService.liveReverseGeocode)
    }

    public init(
        cacheService: GRDBSpatialCacheMaintenanceService,
        reverseGeocode: @escaping (CLLocation) async -> EstimatedAddressReadData?
    ) {
        self.cacheService = cacheService
        self.reverseGeocode = reverseGeocode
    }

    public func estimatedAddress(near location: SSGeoLocation) async -> EstimatedAddressReadData? {
        if let cachedAddress = try? cacheService.cachedEstimatedAddress(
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
    static func liveReverseGeocode(_ location: CLLocation) async -> EstimatedAddressReadData? {
        let geocoder = Geocoder(geocoder: CLGeocoder())
        return await withCheckedContinuation { continuation in
            geocoder.geocodeLocation(location: location) { results in
                continuation.resume(returning: results?.first?.estimatedAddressReadData)
            }
        }
    }
}
