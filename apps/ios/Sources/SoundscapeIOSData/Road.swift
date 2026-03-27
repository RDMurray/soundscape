// Copyright (c) Soundscape Community Contributers.

import CoreLocation

public protocol Road: POI {
    var roadType: String { get }
    var isRoundabout: Bool { get }
    var roadCoordinates: [CLLocationCoordinate2D]? { get }
}
