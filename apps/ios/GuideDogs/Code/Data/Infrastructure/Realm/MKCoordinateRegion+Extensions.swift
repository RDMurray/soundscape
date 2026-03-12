// Copyright (c) Soundscape Community Contributers.

import Foundation
import MapKit

extension MKCoordinateRegion {
    var northWest: CLLocationCoordinate2D {
        CLLocationCoordinate2D(
            latitude: center.latitude + (span.latitudeDelta / 2.0),
            longitude: center.longitude - (span.longitudeDelta / 2.0)
        )
    }

    var southEast: CLLocationCoordinate2D {
        CLLocationCoordinate2D(
            latitude: center.latitude - (span.latitudeDelta / 2.0),
            longitude: center.longitude + (span.longitudeDelta / 2.0)
        )
    }
}

extension NSPredicate {
    convenience init(centerCoordinate: CLLocationCoordinate2D,
                     span: CLLocationDistance,
                     latitudeKey: String = "latitude",
                     longitudeKey: String = "longitude") {
        self.init(
            region: MKCoordinateRegion(
                center: centerCoordinate,
                latitudinalMeters: span,
                longitudinalMeters: span
            ),
            latitudeKey: latitudeKey,
            longitudeKey: longitudeKey
        )
    }

    convenience init(region: MKCoordinateRegion,
                     latitudeKey: String = "latitude",
                     longitudeKey: String = "longitude") {
        let format = "\(latitudeKey) < %f AND \(latitudeKey) > %f AND \(longitudeKey) > %f AND \(longitudeKey) < %f"
        let topLeft = region.northWest
        let bottomRight = region.southEast

        self.init(
            format: format,
            topLeft.latitude,
            bottomRight.latitude,
            topLeft.longitude,
            bottomRight.longitude
        )
    }
}
