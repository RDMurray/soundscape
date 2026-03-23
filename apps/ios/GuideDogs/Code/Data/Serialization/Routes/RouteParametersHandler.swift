//
//  RouteParametersHandler.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation
import SSDataContracts
import SSGeo
import SoundscapeIOSRealm

enum RouteParametersHandlerError: Error {
    case tasksInProgress
    case resourcesNil
}

@MainActor
class RouteParametersHandler {
    
    // MARK: Typealias
    
    typealias RouteCompletion = (Result<Route, Error>) -> Void
    
    // MARK: Enum
    
    private class DispatchGroupResources {
        let group = DispatchGroup()
        var success: [RouteWaypoint] = []
        var failure: Error?
    }
    
    // MARK: Properties
    
    private var current: DispatchGroupResources?
    
    var isActive: Bool {
        return current != nil
    }
    
    /**
     * Initializes a route that is being imported from a URL resource (e.g.,
     * sharing activity) and associated markers may not exist the Realm database.
     *
     * Fetches marker data for route waypoints
     *
     * - Parameters:
     *     - parameters: Imported data
     *     - completion: `Route` objects initialized from the imported data
     */
    func makeRoute(from parameters: RouteParameters, completion: @escaping RouteCompletion) {
        guard isActive == false else {
            completion(.failure(RouteParametersHandlerError.tasksInProgress))
            return
        }
        
        current = DispatchGroupResources()
        
        guard let current = current else {
            completion(.failure(RouteParametersHandlerError.resourcesNil))
            return
        }
        
        parameters.waypoints.forEach { [weak self] waypointParameters in
            guard let `self` = self else {
                return
            }
            
            current.group.enter()

            let finish: (Result<RouteWaypoint, Error>) -> Void = { result in
                switch result {
                case .success(let value): current.success.append(value)
                case .failure(let error): current.failure = error
                }

                current.group.leave()
            }

            if let marker = waypointParameters.marker {
                marker.fetchMarker { result in
                    switch result {
                    case .success(let detail):
                        let coordinate = SSGeoCoordinate(latitude: detail.location.coordinate.latitude,
                                                         longitude: detail.location.coordinate.longitude)
                        let waypoint = RouteWaypoint(index: waypointParameters.index,
                                                    markerId: waypointParameters.markerId,
                                                    importedReferenceEntity: ReferenceEntity(id: waypointParameters.markerId,
                                                                                            entityKey: detail.entity?.key,
                                                                                            lastUpdatedDate: detail.lastUpdatedDate,
                                                                                            lastSelectedDate: nil,
                                                                                            isNew: detail.isNew,
                                                                                            isTemp: true,
                                                                                            coordinate: coordinate,
                                                                                            nickname: detail.nickname,
                                                                                            estimatedAddress: detail.estimatedAddress,
                                                                                            annotation: detail.annotation))
                        finish(.success(waypoint))
                    case .failure(let error):
                        finish(.failure(error))
                    }
                }
                return
            }

            Task { @MainActor in
                guard await DataContractRegistry.spatialData.referenceEntity(byID: waypointParameters.markerId) != nil else {
                    finish(.failure(ImportMarkerError.failedToFetchMarker))
                    return
                }

                let waypoint = RouteWaypoint(index: waypointParameters.index,
                                             markerId: waypointParameters.markerId,
                                             importedReferenceEntity: nil)
                finish(.success(waypoint))
            }
        }
        
        current.group.notify(queue: DispatchQueue.main, execute: { [weak self] in
            guard let self else {
                return
            }

            if let error = current.failure {
                // Failed to fetch and initialize one or more waypoints
                completion(.failure(error))
                self.current = nil
                return
            }

            Task { @MainActor in
                let firstWaypointCoordinate = await Route.firstWaypointCoordinate(for: parameters.waypoints,
                                                                                  using: DataContractRegistry.spatialData)

                var value = Route(name: parameters.name,
                                  description: parameters.routeDescription,
                                  waypoints: current.success,
                                  firstWaypointCoordinate: firstWaypointCoordinate)

                // Save ID
                value.id = parameters.id

                // Optional Parameters

                if let pCreatedDate = parameters.createdDate {
                    value.createdDate = pCreatedDate
                }

                if let pLastUpdatedDate = parameters.lastUpdatedDate {
                    value.lastUpdatedDate = pLastUpdatedDate
                }

                if let pLastSelectedDate = parameters.lastSelectedDate {
                    value.lastSelectedDate = pLastSelectedDate
                }

                completion(.success(value))
                self.current = nil
            }
        })
    }
    
}
