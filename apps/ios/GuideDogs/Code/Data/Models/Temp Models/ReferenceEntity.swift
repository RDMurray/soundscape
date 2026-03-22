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

typealias ReferenceEntity = SSDataDomain.ReferenceEntity

@MainActor
extension ReferenceEntity {
    var cachedAddressRecord: SSDataContracts.AddressCacheRecord? {
        SpatialDataCacheRuntime.referenceEntityCachedAddressRecord(byID: id)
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

        guard let entity = SpatialDataCacheRuntime.referenceEntityPOI(byID: id) else {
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
        if let poi = SpatialDataCacheRuntime.referenceEntityPOI(byID: id) {
            return poi.distanceToClosestLocation(from: location)
        }

        return SSGeoMath.distanceMeters(from: coordinate, to: location.coordinate.ssGeoCoordinate)
    }

    func bearingToClosestLocation(from location: CLLocation) -> CLLocationDirection {
        if let poi = SpatialDataCacheRuntime.referenceEntityPOI(byID: id) {
            return poi.bearingToClosestLocation(from: location)
        }

        return SSGeoMath.initialBearingDegrees(from: location.coordinate.ssGeoCoordinate, to: coordinate)
    }

    func closestLocation(from location: CLLocation) -> CLLocation {
        if let poi = SpatialDataCacheRuntime.referenceEntityPOI(byID: id) {
            return poi.closestLocation(from: location, useEntranceIfAvailable: true)
        }

        return coordinate.clLocation
    }

    func getPOI() -> POI {
        SpatialDataCacheRuntime.referenceEntityPOI(byID: id) ?? GenericLocation(ref: self)
    }
}
