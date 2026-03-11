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

@MainActor
struct RealmSpatialWriteContract: SpatialWriteContract {
    func addRoute(_ route: Route) async throws {
        let spatialRead = DataContractRegistry.spatialRead
        let firstWaypointCoordinate = await resolveFirstWaypointCoordinate(for: route, using: spatialRead)
        try await Route.add(route,
                            firstWaypointCoordinate: firstWaypointCoordinate,
                            using: spatialRead)
    }

    func deleteRoute(id: String) async throws {
        try Route.delete(id)
    }

    func updateRoute(_ route: Route) async throws {
        let spatialRead = DataContractRegistry.spatialRead
        let firstWaypointCoordinate = await resolveFirstWaypointCoordinate(for: route,
                                                                           using: spatialRead)
        let waypointDetails = await route.waypoints.locationDetails(using: spatialRead)
        try Route.update(id: route.id,
                         name: route.name,
                         description: route.routeDescription,
                         waypoints: waypointDetails,
                         firstWaypointCoordinate: firstWaypointCoordinate)
    }

    func addReferenceEntity(entityKey: String, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        try await RealmReferenceEntity.add(entityKey: entityKey,
                                           nickname: nickname,
                                           estimatedAddress: estimatedAddress,
                                           annotation: annotation,
                                           context: nil,
                                           using: DataContractRegistry.spatialRead)
    }

    func addReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        try await RealmReferenceEntity.add(location: location,
                                           nickname: nickname,
                                           estimatedAddress: estimatedAddress,
                                           annotation: annotation,
                                           temporary: false,
                                           context: nil,
                                           using: DataContractRegistry.spatialRead)
    }

    func updateReferenceEntity(id: String, location: SSGeoCoordinate?, nickname: String?, estimatedAddress: String?, annotation: String?) async throws {
        try await RealmReferenceEntity.update(id: id,
                                              location: location?.clCoordinate,
                                              nickname: nickname,
                                              address: estimatedAddress,
                                              annotation: annotation,
                                              context: nil,
                                              isTemp: false,
                                              using: DataContractRegistry.spatialRead)
    }

    func markReferenceEntitySelected(id: String) async throws {
        try RealmReferenceEntity.markSelected(id: id)
    }

    func markPointOfInterestSelected(entityKey: String) async throws {
        guard let selectablePOI = await DataContractRegistry.spatialRead.poi(byKey: entityKey) as? SelectablePOI else {
            return
        }

        var mutablePOI = selectablePOI

        try autoreleasepool {
            let cache = try RealmHelper.getCacheRealm()
            try cache.write {
                mutablePOI.lastSelectedDate = Date()
            }
        }
    }

    func removeReferenceEntity(id: String) async throws {
        try await RealmReferenceEntity.remove(id: id, using: DataContractRegistry.spatialRead)
    }

    private func resolveFirstWaypointCoordinate(for route: Route,
                                                using spatialRead: ReferenceReadContract) async -> CLLocationCoordinate2D? {
        await Route.firstWaypointCoordinate(for: route.waypoints, using: spatialRead)
    }
}

@MainActor
struct RealmSpatialMaintenanceWriteContract: SpatialMaintenanceWriteContract {
    func importRouteFromCloud(_ route: Route) async throws {
        let firstWaypointCoordinate = await resolveFirstWaypointCoordinate(for: route,
                                                                           using: DataContractRegistry.spatialRead)
        try Route.importFromCloud(route, firstWaypointCoordinate: firstWaypointCoordinate)
    }

    func importReferenceEntityFromCloud(markerParameters: MarkerParameters, entity: POI) async throws {
        try await RealmReferenceEntity.importFromCloud(markerParameters: markerParameters,
                                                       entity: entity,
                                                       using: DataContractRegistry.spatialRead)
    }

    func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
        if let entity = location.entity {
            switch entity.source {
            case .osm:
                if let existingPOI = await DataContractRegistry.spatialRead.poi(byKey: entity.lookupInformation) {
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

    func removeAllReferenceEntities() async throws {
        try await RealmReferenceEntity.removeAllForCacheReset()
    }

    func removeAllRoutes() async throws {
        let routes = await DataContractRegistry.spatialRead.routes()

        for route in routes {
            try Route.delete(route.id)
        }
    }

    func clearNewReferenceEntitiesAndRoutes() async throws {
        try RealmReferenceEntity.clearNew()
        try Route.clearNew()
    }

    func restoreCachedAddresses(_ addresses: [AddressCacheRecord]) async throws {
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

    func cleanCorruptReferenceEntities() async throws {
        try await RealmReferenceEntity.cleanCorruptEntities(using: DataContractRegistry.spatialRead)
    }

    private func resolveFirstWaypointCoordinate(for route: Route,
                                                using spatialRead: ReferenceReadContract) async -> CLLocationCoordinate2D? {
        await Route.firstWaypointCoordinate(for: route.waypoints, using: spatialRead)
    }
}
