//
//  Route.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import CoreLocation
import SSDataContracts
import SSDataDomain

typealias Route = SSDataDomain.Route

@MainActor
extension Route {
    init(from parameters: RouteParameters, firstWaypointCoordinate: CLLocationCoordinate2D?) {
        let parameterWaypoints = parameters.waypoints.map {
            RouteWaypoint(index: $0.index,
                          markerId: $0.markerId,
                          importedReferenceEntity: nil)
        }
        let resolvedFirstWaypointCoordinate = firstWaypointCoordinate
            ?? parameterWaypoints.ordered.first?.importedReferenceEntity?.coordinate.clCoordinate

        self.init(id: parameters.id,
                  name: parameters.name,
                  routeDescription: parameters.routeDescription,
                  waypoints: parameterWaypoints,
                  firstWaypointLatitude: resolvedFirstWaypointCoordinate?.latitude,
                  firstWaypointLongitude: resolvedFirstWaypointCoordinate?.longitude,
                  isNew: true,
                  createdDate: parameters.createdDate ?? Date(),
                  lastUpdatedDate: parameters.lastUpdatedDate ?? Date(),
                  lastSelectedDate: parameters.lastSelectedDate ?? Date(),
                  reversedRouteId: nil)
    }
}
