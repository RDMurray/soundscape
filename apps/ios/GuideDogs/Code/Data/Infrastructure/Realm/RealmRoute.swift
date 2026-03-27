//
//  RealmRoute.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import RealmSwift
import CoreLocation
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSData

extension Route {
    var realmObject: RealmRoute {
        RealmRoute(route: self)
    }

    init(realmRoute: RealmRoute) {
        self.init(id: realmRoute.id,
                  name: realmRoute.name,
                  routeDescription: realmRoute.routeDescription,
                  waypoints: realmRoute.waypoints.map(\.domainModel),
                  firstWaypointLatitude: realmRoute.firstWaypointLatitude,
                  firstWaypointLongitude: realmRoute.firstWaypointLongitude,
                  isNew: realmRoute.isNew,
                  createdDate: realmRoute.createdDate,
                  lastUpdatedDate: realmRoute.lastUpdatedDate,
                  lastSelectedDate: realmRoute.lastSelectedDate,
                  reversedRouteId: realmRoute.reversedRouteId)
    }

    @MainActor
    static func firstWaypointCoordinate(for waypoints: [RouteWaypoint]) -> CLLocationCoordinate2D? {
        guard let first = waypoints.ordered.first else {
            return nil
        }

        if let markerCoordinate = markerCoordinate(forMarkerID: first.markerId) {
            return markerCoordinate
        }

        return first.importedReferenceEntity?.coordinate.clCoordinate
    }

    @MainActor
    static func firstWaypointCoordinate(for waypoints: [RouteWaypoint], using spatialRead: any SpatialReadContract) async -> CLLocationCoordinate2D? {
        guard let first = waypoints.ordered.first else {
            return nil
        }

        if let markerCoordinate = await markerCoordinate(forMarkerID: first.markerId, using: spatialRead) {
            return markerCoordinate
        }

        return first.importedReferenceEntity?.coordinate.clCoordinate
    }

    @MainActor
    static func firstWaypointCoordinate(for waypoints: [RouteWaypointParameters], using spatialRead: any SpatialReadContract) async -> CLLocationCoordinate2D? {
        guard let first = waypoints.min(by: { $0.index < $1.index }) else {
            return nil
        }

        if let markerCoordinate = first.marker?.location.coordinate {
            return CLLocationCoordinate2D(latitude: markerCoordinate.latitude,
                                          longitude: markerCoordinate.longitude)
        }

        return await markerCoordinate(forMarkerID: first.markerId, using: spatialRead)
    }

    @MainActor
    static func markerCoordinate(forMarkerID markerID: String) -> CLLocationCoordinate2D? {
        do {
            return try GRDBUserDataStore().referenceEntity(byID: markerID)?.coordinate.clCoordinate
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load route marker \(markerID) from GRDB: \(error)")
            return nil
        }
    }

    @MainActor
    static func markerCoordinate(forMarkerID markerID: String, using spatialRead: any SpatialReadContract) async -> CLLocationCoordinate2D? {
        guard let marker = await spatialRead.referenceEntity(byID: markerID) else {
            return nil
        }

        return marker.coordinate.clCoordinate
    }
}

class RealmRoute: Object, ObjectKeyIdentifiable {

    // MARK: Properties

    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var name: String
    @Persisted var routeDescription: String?
    @Persisted var waypoints: List<RealmRouteWaypoint>
    @Persisted var firstWaypointLatitude: CLLocationDegrees?
    @Persisted var firstWaypointLongitude: CLLocationDegrees?
    @Persisted var isNew: Bool = true
    @Persisted var createdDate: Date = Date()
    @Persisted var lastUpdatedDate: Date = Date()
    @Persisted var lastSelectedDate: Date = Date()
    @Persisted var reversedRouteId: String?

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
    convenience init(route: Route) {
        let firstWaypointCoordinate: CLLocationCoordinate2D?
        if let latitude = route.firstWaypointLatitude, let longitude = route.firstWaypointLongitude {
            firstWaypointCoordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        } else {
            firstWaypointCoordinate = nil
        }

        self.init(route: route, firstWaypointCoordinate: firstWaypointCoordinate)
    }

    convenience init(route: Route, firstWaypointCoordinate: CLLocationCoordinate2D?) {
        self.init()
        applyRouteSnapshot(route, firstWaypointCoordinate: firstWaypointCoordinate)
    }
}

extension RealmRoute {
    var domainModel: Route {
        Route(realmRoute: self)
    }

    func replaceWaypoints(with waypoints: [RouteWaypoint]) {
        self.waypoints.removeAll()
        self.waypoints.append(objectsIn: waypoints.map { $0.realmObject })
    }

    func setFirstWaypointCoordinate(_ coordinate: CLLocationCoordinate2D?) {
        firstWaypointLatitude = coordinate?.latitude
        firstWaypointLongitude = coordinate?.longitude
    }

    func applyRouteSnapshot(_ route: Route, firstWaypointCoordinate: CLLocationCoordinate2D?) {
        id = route.id
        name = route.name
        routeDescription = route.routeDescription
        replaceWaypoints(with: route.waypoints)
        setFirstWaypointCoordinate(firstWaypointCoordinate)
        isNew = route.isNew
        createdDate = route.createdDate
        lastUpdatedDate = route.lastUpdatedDate
        lastSelectedDate = route.lastSelectedDate
        reversedRouteId = route.reversedRouteId
    }

    func applyRouteUpdate(name: String,
                          routeDescription: String?,
                          waypoints: [RouteWaypoint],
                          firstWaypointCoordinate: CLLocationCoordinate2D?,
                          reversedRouteId: String?,
                          at date: Date) {
        self.name = name
        self.routeDescription = routeDescription
        replaceWaypoints(with: waypoints)
        setFirstWaypointCoordinate(firstWaypointCoordinate)
        self.reversedRouteId = reversedRouteId
        lastSelectedDate = date
        lastUpdatedDate = date
    }

    func linkReversedRoute(_ route: RealmRoute) {
        reversedRouteId = route.id
        route.reversedRouteId = id
    }

    func unlinkReversedRoute(_ route: RealmRoute) {
        reversedRouteId = nil
        route.reversedRouteId = nil
    }
}
