// Copyright (c) Soundscape Community Contributers.

import SSDataContracts
import SSDataDomain

public extension MarkerParameters {
    @MainActor
    init?(markerId: String, using spatialRead: any SpatialReadContract) async {
        guard let parameters = await spatialRead.markerParameters(byID: markerId) else {
            return nil
        }

        self = parameters
    }
}

public extension RouteParameters {
    @MainActor
    init?(route: Route, context: Context, using spatialRead: any SpatialReadContract) async {
        let id = route.id
        let name = route.name
        let routeDescription = route.routeDescription
        var waypoints: [RouteWaypointParameters] = []
        waypoints.reserveCapacity(route.waypoints.count)

        for waypoint in route.waypoints {
            let marker = await spatialRead.markerParameters(byID: waypoint.markerId)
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
