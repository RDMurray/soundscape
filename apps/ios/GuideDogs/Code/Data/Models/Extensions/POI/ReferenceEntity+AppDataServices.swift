//
//  ReferenceEntity+AppDataServices.swift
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
    func resolvedPOI(using dataServices: AppDataServices) async -> POI? {
        guard let entityKey else {
            return nil
        }

        return await dataServices.pointsOfInterest.pointOfInterest(byKey: entityKey)
    }

    private func resolvedPointOfInterest(using dataServices: AppDataServices) -> POI? {
        dataServices.resolvedSpatialData.pointOfInterest(byKey: entityKey)
    }

    func name(using dataServices: AppDataServices) -> String {
        preferredName(resolvedPointOfInterest: resolvedPointOfInterest(using: dataServices))
    }

    func address(using dataServices: AppDataServices) -> String {
        formattedAddress(
            resolvedPointOfInterest: resolvedPointOfInterest(using: dataServices),
            nearName: { GDLocalizedString("directions.near_name", $0) },
            unknownAddress: GDLocalizedString("directions.unknown_address")
        )
    }

    func displayAddress(using dataServices: AppDataServices) -> String {
        formattedDisplayAddress(
            resolvedPointOfInterest: resolvedPointOfInterest(using: dataServices),
            nearName: { GDLocalizedString("directions.near_name", $0) },
            unknownAddress: GDLocalizedString("directions.unknown_address"),
            isResolvedPointOfInterestAddress: resolvedPointOfInterest(using: dataServices)?.isAddress ?? false
        )
    }

    func distanceToClosestLocation(from location: CLLocation, using dataServices: AppDataServices) -> CLLocationDistance {
        distanceToClosestLocation(from: location, resolvedPointOfInterest: resolvedPointOfInterest(using: dataServices))
    }

    func bearingToClosestLocation(from location: CLLocation, using dataServices: AppDataServices) -> CLLocationDirection {
        bearingToClosestLocation(from: location, resolvedPointOfInterest: resolvedPointOfInterest(using: dataServices))
    }

    func closestLocation(from location: CLLocation, using dataServices: AppDataServices) -> CLLocation {
        closestLocation(from: location, resolvedPointOfInterest: resolvedPointOfInterest(using: dataServices))
    }

    func getPOI(using dataServices: AppDataServices) -> POI {
        pointOfInterest(resolvedPointOfInterest: resolvedPointOfInterest(using: dataServices))
    }
}
