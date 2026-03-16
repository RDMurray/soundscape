// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import SSDataContracts
import SSDataDomain
import SoundscapeIOSData

@MainActor
public enum IntersectionFactory { }

public extension IntersectionFactory {
    static func synthesized(key: String,
                            coordinate: CLLocationCoordinate2D,
                            roadIDs: [String]) -> Intersection {
        Intersection.synthesized(key: key, coordinate: coordinate, roadIDs: roadIDs)
    }
}
