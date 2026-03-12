// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation

public extension POI {
    func distanceToClosestLocation(from location: CLLocation) -> CLLocationDistance {
        distanceToClosestLocation(from: location, useEntranceIfAvailable: true)
    }

    func bearingToClosestLocation(from location: CLLocation) -> CLLocationDirection {
        bearingToClosestLocation(from: location, useEntranceIfAvailable: true)
    }

    func closestLocation(from location: CLLocation) -> CLLocation {
        closestLocation(from: location, useEntranceIfAvailable: true)
    }
}
