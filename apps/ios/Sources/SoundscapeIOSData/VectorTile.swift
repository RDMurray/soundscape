// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataContracts
import SSGeo

public typealias VectorTile = SSDataContracts.VectorTile

public extension SSDataContracts.VectorTile {
    nonisolated static func tilesForRegion(_ location: CLLocation,
                                           radius: CLLocationDistance,
                                           zoom zoomLevel: UInt) -> [SSDataContracts.VectorTile] {
        tilesForRegion(location.ssGeoLocation, radiusMeters: radius, zoom: zoomLevel)
    }

    nonisolated static func tileForLocation(_ location: CLLocation,
                                            zoom zoomLevel: UInt) -> SSDataContracts.VectorTile {
        tileForLocation(location.ssGeoLocation, zoom: zoomLevel)
    }
}
