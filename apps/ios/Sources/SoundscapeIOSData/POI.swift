// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import SSDataDomain
import SSGeo

public typealias POI = SSDataDomain.POI
public typealias SelectablePOI = SSDataDomain.SelectablePOI
public typealias MatchablePOI = SSDataDomain.MatchablePOI

public extension SSDataDomain.POI {
    var centroidCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: centroidLatitude, longitude: centroidLongitude)
    }

    var centroidLocation: CLLocation {
        centroidSSGeoLocation.clLocation
    }

    func contains(location: CLLocationCoordinate2D) -> Bool {
        contains(location: location.ssGeoCoordinate)
    }

    func closestLocation(from location: CLLocation, useEntranceIfAvailable: Bool) -> CLLocation {
        closestLocation(from: location.ssGeoLocation, useEntranceIfAvailable: useEntranceIfAvailable).clLocation
    }

    func distanceToClosestLocation(from location: CLLocation, useEntranceIfAvailable: Bool) -> CLLocationDistance {
        distanceToClosestLocation(from: location.ssGeoLocation, useEntranceIfAvailable: useEntranceIfAvailable)
    }

    func bearingToClosestLocation(from location: CLLocation, useEntranceIfAvailable: Bool) -> CLLocationDirection {
        bearingToClosestLocation(from: location.ssGeoLocation, useEntranceIfAvailable: useEntranceIfAvailable)
    }
}
