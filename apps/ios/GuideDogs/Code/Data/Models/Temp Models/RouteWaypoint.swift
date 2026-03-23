//
//  RouteWaypoint.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSRealm

/*
 Represents the waypoints belonging to a route.

 Each waypoint in the `Route` object is represented by
 an existing marker reference (e.g., `markerId`) and an
 index that reflects the waypoint's ordering within the
 route.
 */
typealias RouteWaypoint = SSDataDomain.RouteWaypoint

@MainActor
extension Array where Element == RouteWaypoint {
    func locationDetails(using spatialRead: any SoundscapeIOSRealm.SpatialReadContract) async -> [LocationDetail] {
        var details: [LocationDetail] = []

        for waypoint in self {
            if let importedReferenceEntity = waypoint.importedReferenceEntity {
                details.append(LocationDetail(marker: importedReferenceEntity))
                continue
            }

            guard let marker = await spatialRead.referenceEntity(byID: waypoint.markerId) else {
                continue
            }

            details.append(LocationDetail(marker: marker))
        }

        return details
    }
}
