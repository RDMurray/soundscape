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
    private var poi: POI? {
        SpatialDataCacheRuntime.referenceEntityPOI(byID: id)
    }

    var cachedAddressRecord: SSDataContracts.AddressCacheRecord? {
        SpatialDataCacheRuntime.referenceEntityCachedAddressRecord(byID: id)
    }

    var name: String {
        nickname ?? givenLocalizedName
    }

    var givenLocalizedName: String {
        getPOI().localizedName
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
        if name != givenLocalizedName
            && !address.localizedCaseInsensitiveContains(givenLocalizedName)
            && cachedAddressRecord == nil {
            return "\(givenLocalizedName)\n\(address)"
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
