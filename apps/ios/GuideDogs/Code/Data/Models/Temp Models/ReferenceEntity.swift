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

typealias Intersection = SoundscapeIOSData.Intersection
typealias ReferenceEntity = SSDataDomain.ReferenceEntity

@MainActor
extension ReferenceEntity {
    func resolvedPOI() async -> POI? {
        guard let entityKey else {
            return nil
        }

        return await StorageServiceRegistry.pointsOfInterest.pointOfInterest(byKey: entityKey)
    }

    private var poi: POI? {
        StorageServiceRegistry.resolvedPointOfInterest(byKey: entityKey)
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
            && !(poi?.isAddress ?? false) {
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
