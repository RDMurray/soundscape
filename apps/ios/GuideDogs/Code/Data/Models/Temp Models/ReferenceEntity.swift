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

@MainActor
extension ReferenceEntity {
    func resolvedPOI() async -> POI? {
        guard let entityKey else {
            return nil
        }

        return await AppContext.shared.dataServices.pointsOfInterest.pointOfInterest(byKey: entityKey)
    }

    private var resolvedPointOfInterest: POI? {
        AppContext.shared.dataServices.resolvedSpatialData.pointOfInterest(byKey: entityKey)
    }

    var name: String {
        preferredName(resolvedPointOfInterest: resolvedPointOfInterest)
    }

    var address: String {
        formattedAddress(
            resolvedPointOfInterest: resolvedPointOfInterest,
            nearName: { GDLocalizedString("directions.near_name", $0) },
            unknownAddress: GDLocalizedString("directions.unknown_address")
        )
    }

    var displayAddress: String {
        formattedDisplayAddress(
            resolvedPointOfInterest: resolvedPointOfInterest,
            nearName: { GDLocalizedString("directions.near_name", $0) },
            unknownAddress: GDLocalizedString("directions.unknown_address"),
            isResolvedPointOfInterestAddress: resolvedPointOfInterest?.isAddress ?? false
        )
    }

    func distanceToClosestLocation(from location: CLLocation) -> CLLocationDistance {
        distanceToClosestLocation(from: location, resolvedPointOfInterest: resolvedPointOfInterest)
    }

    func bearingToClosestLocation(from location: CLLocation) -> CLLocationDirection {
        bearingToClosestLocation(from: location, resolvedPointOfInterest: resolvedPointOfInterest)
    }

    func closestLocation(from location: CLLocation) -> CLLocation {
        closestLocation(from: location, resolvedPointOfInterest: resolvedPointOfInterest)
    }

    func getPOI() -> POI {
        pointOfInterest(resolvedPointOfInterest: resolvedPointOfInterest)
    }
}
