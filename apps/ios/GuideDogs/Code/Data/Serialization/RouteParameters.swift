//
//  RouteParameters.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import SSDataContracts
import SSDataDomain
import SoundscapeIOSData

extension SSDataContracts.RouteParameters {
    @MainActor
    init?(route: SSDataDomain.Route, context: Context) async {
        guard let parameters = await AppContext.shared.dataServices.routes.routeParameters(for: route, context: context) else {
            return nil
        }

        self = parameters
    }

    @MainActor
    init?(routeDetail: RouteDetail, context: Context) {
        let waypoints = routeDetail.waypoints.enumerated().compactMap { index, detail -> RouteWaypointParameters? in
            guard let markerId = detail.markerId else {
                return nil
            }

            switch context {
            case .backup:
                return RouteWaypointParameters(index: index, markerId: markerId, marker: nil)
            case .share:
                guard let marker = MarkerParameters(location: detail) else {
                    return nil
                }

                return RouteWaypointParameters(index: index, markerId: markerId, marker: marker)
            }
        }

        guard waypoints.count == routeDetail.waypoints.count else {
            return nil
        }

        let routeDescription = routeDetail.description
        self.init(id: routeDetail.id,
                  name: routeDetail.displayName,
                  routeDescription: routeDescription,
                  waypoints: waypoints,
                  createdDate: nil,
                  lastUpdatedDate: nil,
                  lastSelectedDate: nil)
    }
}
