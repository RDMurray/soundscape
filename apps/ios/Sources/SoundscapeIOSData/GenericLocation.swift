// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataDomain
import SSGeo

public typealias GenericLocation = SSDataDomain.GenericLocation

public extension SSDataDomain.GenericLocation {
    var location: CLLocation {
        geoCoordinate.clLocation
    }
}
