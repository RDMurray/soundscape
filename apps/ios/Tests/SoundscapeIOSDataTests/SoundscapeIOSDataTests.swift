// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSGeo
import Testing

@testable import SoundscapeIOSData

struct SoundscapeIOSDataTests {
    @Test
    func poiBridgeExposesCoreLocationHelpers() {
        let poi = TestPOI()
        let userLocation = CLLocation(latitude: 47.6200, longitude: -122.3490)

        #expect(poi.centroidCoordinate.latitude == poi.centroidLatitude)
        #expect(poi.centroidCoordinate.longitude == poi.centroidLongitude)
        #expect(poi.closestLocation(from: userLocation).coordinate.latitude == poi.centroidLatitude)
        #expect(poi.distanceToClosestLocation(from: userLocation) >= 0)
    }

    @Test
    func genericLocationBridgeExposesCoreLocationValue() {
        let location = GenericLocation(lat: 47.6205, lon: -122.3493, name: "Space Needle")

        #expect(location.location.coordinate.latitude == 47.6205)
        #expect(location.location.coordinate.longitude == -122.3493)
    }

    @Test
    func vectorTileBridgeAcceptsCoreLocation() {
        let location = CLLocation(latitude: 47.6205, longitude: -122.3493)

        let tile = VectorTile.tileForLocation(location, zoom: 16)
        let regionTiles = VectorTile.tilesForRegion(location, radius: 20, zoom: 16)

        #expect(tile.quadKey.isEmpty == false)
        #expect(regionTiles.contains(tile))
    }
}

private struct TestPOI: SelectablePOI {
    let key = "poi"
    let name = "Test POI"
    let localizedName = "Test POI"
    let superCategory = "place"
    let addressLine: String? = "Seattle"
    let streetName: String? = "Broad St"
    let centroidCoordinate = SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493)
    var lastSelectedDate: Date? = nil

    func contains(location: SSGeoCoordinate) -> Bool {
        location == centroidSSGeoCoordinate
    }

    func closestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> SSGeoLocation {
        centroidSSGeoLocation
    }

    func distanceToClosestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> Double {
        centroidSSGeoCoordinate.distance(to: location.coordinate)
    }

    func bearingToClosestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> Double {
        location.coordinate.initialBearing(to: centroidSSGeoCoordinate)
    }
}
