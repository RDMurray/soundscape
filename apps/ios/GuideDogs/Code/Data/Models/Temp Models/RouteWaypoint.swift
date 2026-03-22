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
extension RouteWaypoint {
    func locationDetail(using spatialRead: any SoundscapeIOSRealm.SpatialReadContract) async -> LocationDetail? {
        if let importedReferenceEntity {
            return LocationDetail(marker: importedReferenceEntity)
        }

        guard let marker = await spatialRead.referenceEntity(byID: markerId) else {
            return nil
        }

        return LocationDetail(marker: marker)
    }

    /**
     * Initializes a waypoint for a persisted marker id.
     *
     * - Parameters:
     *     - index: Index of the waypoint
     *     - markerId: ID for the marker
     */
    init(index: Int, markerId: String) {
        self.init(index: index, markerId: markerId, importedReferenceEntity: nil)
    }

    /**
     * Initializes a waypoint from a marker that exists in the Realm database.
     *
     * - Parameters:
     *     - index: Index of the waypoint
     *     - locationDetail: Data for a marker that exists in Realm database
     */
    init?(index: Int, locationDetail: LocationDetail) {
        guard let markerId = locationDetail.markerId else {
            // Location is not a marker
            return nil
        }

        self.init(index: index, markerId: markerId, importedReferenceEntity: nil)
    }

    /**
     * Initializes a waypoint from a marker that is being imported from a URL resource (e.g.,
     * sharing activity) and has not been added to the Realm database.
     *
     * Initializer should only be called after fetching the associated marker data via `RouteParametersHandler`!
     *
     * - Parameters:
     *     - index: Index of the waypoint
     *     - markerId: ID for imported marker
     *     - importedLocationDetail: Data for marker that is being imported
     */
    init(index: Int, markerId: String, importedLocationDetail: LocationDetail) {
        let coordinate = SSGeoCoordinate(latitude: importedLocationDetail.location.coordinate.latitude,
                                         longitude: importedLocationDetail.location.coordinate.longitude)
        self.init(index: index,
                  markerId: markerId,
                  importedReferenceEntity: ReferenceEntity(id: markerId,
                               entityKey: importedLocationDetail.entity?.key,
                               lastUpdatedDate: importedLocationDetail.lastUpdatedDate,
                               lastSelectedDate: nil,
                               isNew: importedLocationDetail.isNew,
                               isTemp: true,
                               coordinate: coordinate,
                               nickname: importedLocationDetail.nickname,
                               estimatedAddress: importedLocationDetail.estimatedAddress,
                               annotation: importedLocationDetail.annotation))
    }

    static func validated(index: Int, markerId: String, using spatialRead: any SoundscapeIOSRealm.SpatialReadContract) async -> RouteWaypoint? {
        guard await spatialRead.referenceEntity(byID: markerId) != nil else {
            return nil
        }

        return RouteWaypoint(index: index,
                             markerId: markerId,
                             importedReferenceEntity: nil)
    }
}

@MainActor
extension Array where Element == RouteWaypoint {
    func locationDetails(using spatialRead: any SoundscapeIOSRealm.SpatialReadContract) async -> [LocationDetail] {
        var details: [LocationDetail] = []

        for waypoint in self {
            guard let detail = await waypoint.locationDetail(using: spatialRead) else {
                continue
            }

            details.append(detail)
        }

        return details
    }
}
