// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSData

@MainActor
extension MarkerParameters {
    init?(marker: ReferenceEntity) {
        self.init(entity: marker.getPOI(),
                  markerId: marker.id,
                  estimatedAddress: marker.estimatedAddress,
                  nickname: marker.nickname,
                  annotation: marker.annotation,
                  lastUpdatedDate: marker.lastUpdatedDate)
    }

    init?(markerId: String, using spatialRead: any SpatialReadContract) async {
        guard let marker = await spatialRead.referenceEntity(byID: markerId) else {
            return nil
        }

        let locationMarker = await spatialRead.referenceEntity(byCoordinate: marker.coordinate)
        let resolvedMarker = locationMarker ?? marker

        self.init(entity: resolvedMarker.getPOI(),
                  markerId: markerId,
                  estimatedAddress: resolvedMarker.estimatedAddress,
                  nickname: resolvedMarker.nickname,
                  annotation: resolvedMarker.annotation,
                  lastUpdatedDate: resolvedMarker.lastUpdatedDate)
    }
}

@MainActor
extension RouteParameters {
    init?(route: Route, context: Context, using spatialRead: any SpatialReadContract) async {
        let id = route.id
        let name = route.name
        let routeDescription = route.routeDescription
        var waypoints: [RouteWaypointParameters] = []
        waypoints.reserveCapacity(route.waypoints.count)

        for waypoint in route.waypoints {
            let marker = await MarkerParameters(markerId: waypoint.markerId, using: spatialRead)
            waypoints.append(RouteWaypointParameters(index: waypoint.index, markerId: waypoint.markerId, marker: marker))
        }

        let createdDate = context == .backup ? route.createdDate : nil
        let lastUpdatedDate = context == .backup ? route.lastUpdatedDate : nil
        let lastSelectedDate = context == .backup ? route.lastSelectedDate : nil

        guard context == .backup || waypoints.contains(where: { $0.marker == nil }) == false else {
            return nil
        }

        self.init(id: id,
                  name: name,
                  routeDescription: routeDescription,
                  waypoints: waypoints,
                  createdDate: createdDate,
                  lastUpdatedDate: lastUpdatedDate,
                  lastSelectedDate: lastSelectedDate)
    }
}

@MainActor
extension Route {
    var firstWaypointLocation: CLLocation? {
        guard let latitude = firstWaypointLatitude, let longitude = firstWaypointLongitude else {
            return nil
        }

        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        guard coordinate.isValidLocationCoordinate else {
            return nil
        }

        return CLLocation(coordinate)
    }

    init(name: String, description: String?, waypoints: [RouteWaypoint], firstWaypointCoordinate: CLLocationCoordinate2D?) {
        self.init(name: name,
                  routeDescription: description,
                  waypoints: waypoints)

        if let resolvedFirstWaypointCoordinate = firstWaypointCoordinate ?? Self.firstWaypointCoordinate(for: waypoints) {
            firstWaypointLatitude = resolvedFirstWaypointCoordinate.latitude
            firstWaypointLongitude = resolvedFirstWaypointCoordinate.longitude
        }
    }
}
