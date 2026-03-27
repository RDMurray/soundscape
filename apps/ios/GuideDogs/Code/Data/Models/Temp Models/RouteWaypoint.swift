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
import SoundscapeIOSData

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
    func locationDetails() async -> [LocationDetail] {
        await locationDetails { markerID in
            await StorageServiceRegistry.references.referenceEntity(byID: markerID)
        }
    }

    func locationDetails(using spatialRead: any SoundscapeIOSData.SpatialReadContract) async -> [LocationDetail] {
        await locationDetails { markerID in
            await spatialRead.referenceEntity(byID: markerID)
        }
    }

    private func locationDetails(resolvingReferenceEntity resolve: (String) async -> ReferenceEntity?) async -> [LocationDetail] {
        var details: [LocationDetail] = []

        for waypoint in self {
            if let importedReferenceEntity = waypoint.importedReferenceEntity {
                details.append(LocationDetail(marker: importedReferenceEntity))
                continue
            }

            guard let marker = await resolve(waypoint.markerId) else {
                continue
            }

            details.append(LocationDetail(marker: marker))
        }

        return details
    }
}
