// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import SSDataDomain

public extension SSDataDomain.Route {
    var firstWaypointLocation: CLLocation? {
        guard let latitude = firstWaypointLatitude, let longitude = firstWaypointLongitude else {
            return nil
        }

        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        guard coordinate.isValidSoundscapeLocationCoordinate else {
            return nil
        }

        return CLLocation(coordinate)
    }

    init(name: String, description: String?, waypoints: [RouteWaypoint], firstWaypointCoordinate: CLLocationCoordinate2D?) {
        self.init(name: name,
                  routeDescription: description,
                  waypoints: waypoints)

        let resolvedFirstWaypointCoordinate = firstWaypointCoordinate
            ?? waypoints.ordered.first?.importedReferenceEntity?.coordinate.clCoordinate
        if let resolvedFirstWaypointCoordinate {
            firstWaypointLatitude = resolvedFirstWaypointCoordinate.latitude
            firstWaypointLongitude = resolvedFirstWaypointCoordinate.longitude
        }
    }
}

private extension CLLocationCoordinate2D {
    var isValidSoundscapeLocationCoordinate: Bool {
        CLLocationCoordinate2DIsValid(self)
            && !(latitude == 0.0 && longitude == 0.0)
    }
}
