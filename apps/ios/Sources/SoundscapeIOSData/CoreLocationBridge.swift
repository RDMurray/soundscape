// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSGeo

public extension CLLocation {
    convenience init(_ coordinate: CLLocationCoordinate2D) {
        self.init(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    var ssGeoLocation: SSGeoLocation {
        SSGeoLocation(
            coordinate: coordinate.ssGeoCoordinate,
            altitudeMeters: altitude,
            timestamp: timestamp,
            horizontalAccuracyMeters: horizontalAccuracy >= 0 ? horizontalAccuracy : nil,
            verticalAccuracyMeters: verticalAccuracy >= 0 ? verticalAccuracy : nil,
            speedMetersPerSecond: speed >= 0 ? speed : nil,
            courseDegrees: course >= 0 ? course : nil
        )
    }
}

public extension CLLocationCoordinate2D {
    var ssGeoCoordinate: SSGeoCoordinate {
        SSGeoCoordinate(latitude: latitude, longitude: longitude)
    }
}

public extension SSGeoCoordinate {
    var clCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var clLocation: CLLocation {
        CLLocation(clCoordinate)
    }
}

public extension SSGeoLocation {
    var clLocation: CLLocation {
        guard let timestamp else {
            return coordinate.clLocation
        }

        return CLLocation(
            coordinate: coordinate.clCoordinate,
            altitude: altitudeMeters ?? 0,
            horizontalAccuracy: horizontalAccuracyMeters ?? -1,
            verticalAccuracy: verticalAccuracyMeters ?? -1,
            course: courseDegrees ?? -1,
            speed: speedMetersPerSecond ?? -1,
            timestamp: timestamp
        )
    }
}
