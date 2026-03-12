//
//  RealmSpatialWriteContract.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import CoreLocation
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSData

@MainActor
public struct RealmSpatialWriteContract: SpatialWriteContract {
    private let spatialRead: any SpatialReadContract

    public init(spatialRead: any SpatialReadContract) {
        self.spatialRead = spatialRead
    }

    public func addRoute(_ route: Route) async throws {
        let firstWaypointCoordinate = await resolveFirstWaypointCoordinate(for: route, using: spatialRead)
        try await Route.add(route,
                            firstWaypointCoordinate: firstWaypointCoordinate,
                            using: spatialRead)
    }

    public func deleteRoute(id: String) async throws {
        try Route.delete(id)
    }

    public func updateRoute(_ route: Route) async throws {
        let firstWaypointCoordinate = await resolveFirstWaypointCoordinate(for: route,
                                                                           using: spatialRead)
        try Route.update(id: route.id,
                         name: route.name,
                         description: route.routeDescription,
                         waypoints: route.waypoints,
                         firstWaypointCoordinate: firstWaypointCoordinate)
    }

    public func addReferenceEntity(entityKey: String, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        try await RealmReferenceEntity.add(entityKey: entityKey,
                                           nickname: nickname,
                                           estimatedAddress: estimatedAddress,
                                           annotation: annotation,
                                           context: nil,
                                           using: spatialRead)
    }

    public func addReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        try await RealmReferenceEntity.add(location: location,
                                           nickname: nickname,
                                           estimatedAddress: estimatedAddress,
                                           annotation: annotation,
                                           temporary: false,
                                           context: nil,
                                           using: spatialRead)
    }

    public func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String {
        try await RealmReferenceEntity.add(entityKey: entityKey,
                                           nickname: nil,
                                           estimatedAddress: estimatedAddress,
                                           annotation: nil,
                                           temporary: true,
                                           context: nil,
                                           using: spatialRead)
    }

    public func addTemporaryReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?) async throws -> String {
        try await RealmReferenceEntity.add(location: location,
                                           nickname: nickname,
                                           estimatedAddress: estimatedAddress,
                                           annotation: nil,
                                           temporary: true,
                                           context: nil,
                                           using: spatialRead)
    }

    public func updateReferenceEntity(id: String, location: SSGeoCoordinate?, nickname: String?, estimatedAddress: String?, annotation: String?) async throws {
        try await RealmReferenceEntity.update(id: id,
                                              location: location?.clCoordinate,
                                              nickname: nickname,
                                              address: estimatedAddress,
                                              annotation: annotation,
                                              context: nil,
                                              isTemp: false,
                                              using: spatialRead)
    }

    public func markReferenceEntitySelected(id: String) async throws {
        try RealmReferenceEntity.markSelected(id: id)
    }

    public func setReferenceEntityTemporary(id: String, temporary: Bool) async throws {
        try RealmReferenceEntity.setTemporary(id: id, temporary: temporary)
    }

    public func markPointOfInterestSelected(entityKey: String) async throws {
        guard var selectablePOI = SpatialDataCache.searchByKey(key: entityKey) as? any SelectablePOI else {
            return
        }

        try autoreleasepool {
            let cache = try RealmHelper.getCacheRealm()
            try cache.write {
                selectablePOI.lastSelectedDate = Date()
            }
        }
    }

    public func removeReferenceEntity(id: String) async throws {
        try await RealmReferenceEntity.remove(id: id, using: spatialRead)
    }

    private func resolveFirstWaypointCoordinate(for route: Route,
                                                using spatialRead: any SpatialReadContract) async -> CLLocationCoordinate2D? {
        await Route.firstWaypointCoordinate(for: route.waypoints, using: spatialRead)
    }
}

@MainActor
public struct RealmSpatialMaintenanceWriteContract: SpatialMaintenanceWriteContract {
    private let spatialRead: any SpatialReadContract

    public init(spatialRead: any SpatialReadContract) {
        self.spatialRead = spatialRead
    }

    public func importRouteFromCloud(_ route: Route) async throws {
        let firstWaypointCoordinate = await resolveFirstWaypointCoordinate(for: route,
                                                                           using: spatialRead)
        try Route.importFromCloud(route, firstWaypointCoordinate: firstWaypointCoordinate)
    }

    public func importReferenceEntityFromCloud(markerParameters: MarkerParameters, entity: POI) async throws {
        try await RealmReferenceEntity.importFromCloud(markerParameters: markerParameters,
                                                       entity: entity,
                                                       using: spatialRead)
    }

    public func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
        if let entity = location.entity {
            switch entity.source {
            case .osm:
                if let existingPOI = await spatialRead.poi(byKey: entity.lookupInformation) {
                    return existingPOI
                }

                return try GDASpatialDataResultEntity.addOrUpdateSpatialCacheEntity(
                    id: entity.lookupInformation,
                    parameters: location
                )
            }
        }

        return GenericLocation(lat: location.coordinate.latitude,
                               lon: location.coordinate.longitude,
                               name: location.name)
    }

    public func removeTemporaryReferenceEntities() async throws {
        try RealmReferenceEntity.removeAllTemporary()
    }

    public func removeAllReferenceEntities() async throws {
        try await RealmReferenceEntity.removeAllForCacheReset()
    }

    public func removeAllRoutes() async throws {
        let routes = await spatialRead.routes()

        for route in routes {
            try Route.delete(route.id)
        }
    }

    public func clearNewReferenceEntitiesAndRoutes() async throws {
        try RealmReferenceEntity.clearNew()
        try Route.clearNew()
    }

    public func restoreCachedAddresses(_ addresses: [AddressCacheRecord]) async throws {
        guard let cache = try? RealmHelper.getCacheRealm() else {
            throw RouteDataError.databaseError
        }

        try cache.write {
            for record in addresses {
                let address = Address()
                address.key = record.key
                address.lastSelectedDate = record.lastSelectedDate
                address.name = record.name
                address.addressLine = record.addressLine
                address.streetName = record.streetName
                address.latitude = record.latitude
                address.longitude = record.longitude
                address.centroidLatitude = record.centroidLatitude
                address.centroidLongitude = record.centroidLongitude
                address.searchString = record.searchString
                cache.create(Address.self, value: address, update: .modified)
            }
        }
    }

    public func cleanCorruptReferenceEntities() async throws {
        try await RealmReferenceEntity.cleanCorruptEntities(using: spatialRead)
    }

    private func resolveFirstWaypointCoordinate(for route: Route,
                                                using spatialRead: any SpatialReadContract) async -> CLLocationCoordinate2D? {
        await Route.firstWaypointCoordinate(for: route.waypoints, using: spatialRead)
    }
}
