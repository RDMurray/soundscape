// Copyright (c) Soundscape Community Contributers.

import CoreLocation

public struct Intersection: Hashable, Sendable {
    public let key: String
    public let coordinate: CLLocationCoordinate2D
    public let roadKeys: [String]

    public var latitude: CLLocationDegrees {
        coordinate.latitude
    }

    public var longitude: CLLocationDegrees {
        coordinate.longitude
    }

    public init(key: String, coordinate: CLLocationCoordinate2D, roadKeys: [String]) {
        self.key = key
        self.coordinate = coordinate
        self.roadKeys = roadKeys
    }

    public static func synthesized(
        key: String,
        coordinate: CLLocationCoordinate2D,
        roadIDs: [String]
    ) -> Intersection {
        Intersection(key: key, coordinate: coordinate, roadKeys: roadIDs)
    }

    public static func == (lhs: Intersection, rhs: Intersection) -> Bool {
        lhs.key == rhs.key
            && lhs.coordinate.latitude == rhs.coordinate.latitude
            && lhs.coordinate.longitude == rhs.coordinate.longitude
            && lhs.roadKeys == rhs.roadKeys
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(key)
        hasher.combine(coordinate.latitude)
        hasher.combine(coordinate.longitude)
        hasher.combine(roadKeys)
    }
}
