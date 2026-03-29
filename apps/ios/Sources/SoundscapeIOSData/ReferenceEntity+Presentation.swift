// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataDomain
import SSGeo

public extension ReferenceEntity {
    func pointOfInterest(resolvedPointOfInterest: POI?) -> POI {
        resolvedPointOfInterest ?? GenericLocation(ref: self)
    }

    func localizedName(resolvedPointOfInterest: POI?) -> String {
        pointOfInterest(resolvedPointOfInterest: resolvedPointOfInterest).localizedName
    }

    func preferredName(resolvedPointOfInterest: POI?) -> String {
        nickname ?? localizedName(resolvedPointOfInterest: resolvedPointOfInterest)
    }

    func formattedAddress(
        resolvedPointOfInterest: POI?,
        nearName: (String) -> String,
        unknownAddress: String
    ) -> String {
        let estimated = estimatedAddress.map(nearName) ?? unknownAddress

        guard entityKey != nil else {
            return estimated
        }

        guard let resolvedPointOfInterest else {
            return estimatedAddress ?? unknownAddress
        }

        return resolvedPointOfInterest.addressLine ?? estimated
    }

    func formattedDisplayAddress(
        resolvedPointOfInterest: POI?,
        nearName: (String) -> String,
        unknownAddress: String,
        isResolvedPointOfInterestAddress: Bool
    ) -> String {
        let localizedName = localizedName(resolvedPointOfInterest: resolvedPointOfInterest)
        let name = preferredName(resolvedPointOfInterest: resolvedPointOfInterest)
        let address = formattedAddress(
            resolvedPointOfInterest: resolvedPointOfInterest,
            nearName: nearName,
            unknownAddress: unknownAddress
        )

        if name != localizedName
            && !address.localizedCaseInsensitiveContains(localizedName)
            && !isResolvedPointOfInterestAddress {
            return "\(localizedName)\n\(address)"
        }

        return address
    }

    func distanceToClosestLocation(from location: CLLocation, resolvedPointOfInterest: POI?) -> CLLocationDistance {
        if let resolvedPointOfInterest {
            return resolvedPointOfInterest.distanceToClosestLocation(from: location)
        }

        return SSGeoMath.distanceMeters(from: coordinate, to: location.coordinate.ssGeoCoordinate)
    }

    func bearingToClosestLocation(from location: CLLocation, resolvedPointOfInterest: POI?) -> CLLocationDirection {
        if let resolvedPointOfInterest {
            return resolvedPointOfInterest.bearingToClosestLocation(from: location)
        }

        return SSGeoMath.initialBearingDegrees(from: location.coordinate.ssGeoCoordinate, to: coordinate)
    }

    func closestLocation(from location: CLLocation, resolvedPointOfInterest: POI?) -> CLLocation {
        if let resolvedPointOfInterest {
            return resolvedPointOfInterest.closestLocation(from: location, useEntranceIfAvailable: true)
        }

        return coordinate.clLocation
    }
}
