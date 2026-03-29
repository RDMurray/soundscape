//
//  Array+LocationDetail.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Licensed under the MIT License.
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import CoreLocation
import SSDataDomain

@MainActor
extension Array where Element == LocationDetail {
    var firstWaypointCoordinate: CLLocationCoordinate2D? {
        first?.location.coordinate
    }
    
    var asIdenfifiable: [IdentifiableLocationDetail] {
        return compactMap({ return IdentifiableLocationDetail(locationDetail: $0) })
    }
    
    var asRouteWaypoint: [RouteWaypoint] {
        return enumerated()
            .compactMap { offset, locationDetail in
                guard let markerId = locationDetail.markerId else {
                    return nil
                }

                return RouteWaypoint(index: offset,
                                     markerId: markerId,
                                     importedReferenceEntity: nil)
            }
    }
    
}

@MainActor
extension Array where Element == IdentifiableLocationDetail {
    var firstWaypointCoordinate: CLLocationCoordinate2D? {
        asLocationDetail.firstWaypointCoordinate
    }
    
    var asLocationDetail: [LocationDetail] {
        return compactMap({ return $0.locationDetail })
    }
    
    var asRouteWaypoint: [RouteWaypoint] {
        return asLocationDetail
            .asRouteWaypoint
    }
    
}
