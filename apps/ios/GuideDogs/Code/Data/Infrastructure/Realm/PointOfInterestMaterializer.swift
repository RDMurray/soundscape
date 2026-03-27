//
//  PointOfInterestMaterializer.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import SSDataContracts
import SSDataDomain
import SoundscapeIOSData

@MainActor
public enum PointOfInterestMaterializer {
    public static func materialize(
        from location: LocationParameters,
        resolvePointOfInterestByKey: (String) async -> POI?
    ) async throws -> POI {
        if let entity = location.entity {
            switch entity.source {
            case .osm:
                if let existingPOI = await resolvePointOfInterestByKey(entity.lookupInformation) {
                    return existingPOI
                }

                return GDASpatialDataResultEntity(id: entity.lookupInformation, parameters: location)
            }
        }

        return GenericLocation(lat: location.coordinate.latitude,
                               lon: location.coordinate.longitude,
                               name: location.name)
    }
}
