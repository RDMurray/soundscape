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
enum PointOfInterestMaterializer {
    static func materialize(
        from location: LocationParameters,
        resolvePointOfInterestByKey: (String) async -> POI?
    ) async throws -> POI {
        if let entity = location.entity {
            switch entity.source {
            case .osm:
                if let existingPOI = await resolvePointOfInterestByKey(entity.lookupInformation) {
                    return existingPOI
                }

                return GDASpatialDataResultEntity(id: entity.lookupInformation, parameters: location)
            }
        }

        return GenericLocation(lat: location.coordinate.latitude,
                               lon: location.coordinate.longitude,
                               name: location.name)
    }
}

@MainActor
struct RealmSpatialWriteContract: SpatialWriteContract {
    private let spatialRead: any SpatialReadContract

    init(spatialRead: any SpatialReadContract) {
        self.spatialRead = spatialRead
    }

    func addRoute(_ route: Route) async throws {
        let firstWaypointCoordinate = await resolveFirstWaypointCoordinate(for: route, using: spatialRead)
        try await Route.add(route,
                            firstWaypointCoordinate: firstWaypointCoordinate,
                            using: spatialRead)
    }

    func markRouteSelected(id: String) async throws {
        try Route.updateLastSelectedDate(id: id)
    }

    func deleteRoute(id: String) async throws {
        try Route.delete(id)
    }

    func updateRoute(_ route: Route) async throws {
        let firstWaypointCoordinate = await resolveFirstWaypointCoordinate(for: route,
                                                                           using: spatialRead)
        try Route.update(id: route.id,
                         name: route.name,
                         description: route.routeDescription,
                         waypoints: route.waypoints,
                         firstWaypointCoordinate: firstWaypointCoordinate,
                         reversedRouteId: route.reversedRouteId)
    }

    func addReferenceEntity(entityKey: String, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        try await RealmReferenceEntity.add(entityKey: entityKey,
                                           nickname: nickname,
                                           estimatedAddress: estimatedAddress,
                                           annotation: annotation,
                                           context: nil,
                                           using: spatialRead)
    }

    func addReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        try await RealmReferenceEntity.add(location: location,
                                           nickname: nickname,
                                           estimatedAddress: estimatedAddress,
                                           annotation: annotation,
                                           temporary: false,
                                           context: nil,
                                           using: spatialRead)
    }

    func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String {
        try await RealmReferenceEntity.add(entityKey: entityKey,
                                           nickname: nil,
                                           estimatedAddress: estimatedAddress,
                                           annotation: nil,
                                           temporary: true,
                                           context: nil,
                                           using: spatialRead)
    }

    func addTemporaryReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?) async throws -> String {
        try await RealmReferenceEntity.add(location: location,
                                           nickname: nickname,
                                           estimatedAddress: estimatedAddress,
                                           annotation: nil,
                                           temporary: true,
                                           context: nil,
                                           using: spatialRead)
    }

    func updateReferenceEntity(id: String, location: SSGeoCoordinate?, nickname: String?, estimatedAddress: String?, annotation: String?) async throws {
        try await RealmReferenceEntity.update(id: id,
                                              location: location?.clCoordinate,
                                              nickname: nickname,
                                              address: estimatedAddress,
                                              annotation: annotation,
                                              context: nil,
                                              isTemp: false,
                                              using: spatialRead)
    }

    func markReferenceEntitySelected(id: String) async throws {
        try RealmReferenceEntity.markSelected(id: id)
    }

    func setReferenceEntityTemporary(id: String, temporary: Bool) async throws {
        try RealmReferenceEntity.setTemporary(id: id, temporary: temporary)
    }

    func markPointOfInterestSelected(entityKey: String) async throws {
        _ = try GRDBSpatialCacheMaintenanceService().persistPointOfInterestSelectionDate(forKey: entityKey)
    }

    func removeReferenceEntity(id: String) async throws {
        try await RealmReferenceEntity.remove(id: id, using: spatialRead)
    }

    private func resolveFirstWaypointCoordinate(for route: Route,
                                                using spatialRead: any SpatialReadContract) async -> CLLocationCoordinate2D? {
        await Route.firstWaypointCoordinate(for: route.waypoints, using: spatialRead)
    }
}

@MainActor
struct RealmSpatialMaintenanceWriteContract: SpatialMaintenanceWriteContract {
    private let spatialRead: any SpatialReadContract

    init(spatialRead: any SpatialReadContract) {
        self.spatialRead = spatialRead
    }

    func importRouteFromCloud(_ route: Route) async throws {
        let firstWaypointCoordinate = await resolveFirstWaypointCoordinate(for: route,
                                                                           using: spatialRead)
        try Route.importFromCloud(route, firstWaypointCoordinate: firstWaypointCoordinate)
    }

    func importReferenceEntityFromCloud(markerParameters: MarkerParameters, entity: POI) async throws {
        try await RealmReferenceEntity.importFromCloud(markerParameters: markerParameters,
                                                       entity: entity,
                                                       using: spatialRead)
    }

    func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
        try await PointOfInterestMaterializer.materialize(
            from: location,
            resolvePointOfInterestByKey: { key in
                await spatialRead.poi(byKey: key)
            }
        )
    }

    func removeTemporaryReferenceEntities() async throws {
        try RealmReferenceEntity.removeAllTemporary()
    }

    func removeAllReferenceEntities() async throws {
        try await RealmReferenceEntity.removeAllForCacheReset()
    }

    func removeAllRoutes() async throws {
        let routes = await spatialRead.routes()

        for route in routes {
            try Route.delete(route.id)
        }
    }

    func clearNewReferenceEntitiesAndRoutes() async throws {
        try RealmReferenceEntity.clearNew()
        try Route.clearNew()
    }

    func restoreCachedAddresses(_ addresses: [SSDataContracts.AddressCacheRecord]) async throws {
        guard let cache = try? RealmHelper.getCacheRealm() else {
            throw RouteDataError.databaseError
        }

        try cache.write {
            for record in addresses {
                let address = Address()
                address.key = record.key
                address.lastSelectedDate = record.lastSelectedDate
                address.name = record.name
                address.addressLine = record.estimatedAddress?.addressLine
                address.streetName = record.estimatedAddress?.streetName
                address.latitude = record.coordinate.latitude
                address.longitude = record.coordinate.longitude
                address.centroidLatitude = record.centroidCoordinate.latitude
                address.centroidLongitude = record.centroidCoordinate.longitude
                address.searchString = record.searchString
                cache.create(Address.self, value: address, update: .modified)
            }
        }

        do {
            try GRDBSpatialCacheMaintenanceService().storeCachedAddresses(addresses)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to mirror cached addresses into GRDB: \(error)")
        }
    }

    func cleanCorruptReferenceEntities() async throws {
        try await RealmReferenceEntity.cleanCorruptEntities(using: spatialRead)
    }

    private func resolveFirstWaypointCoordinate(for route: Route,
                                                using spatialRead: any SpatialReadContract) async -> CLLocationCoordinate2D? {
        await Route.firstWaypointCoordinate(for: route.waypoints, using: spatialRead)
    }
}
