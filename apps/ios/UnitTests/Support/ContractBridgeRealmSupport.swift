//
//  ContractBridgeRealmSupport.swift
//  UnitTests
//
//  Copyright (c) Soundscape Community Contributers.
//

import CoreLocation
import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSData
@testable import SoundscapeIOSRealm
@testable import Soundscape

@MainActor
struct GRDBSpatialReadContract: SoundscapeIOSData.SpatialReadContract {
    private let routeStorage: GRDBRouteStorageService
    private let referenceStorage: GRDBReferenceStorageService
    private let pointOfInterestStorage: GRDBPointOfInterestStorageService
    private let spatialGraphRead: GRDBSpatialGraphReadService
    private let cacheService: GRDBSpatialCacheMaintenanceService

    init(userDataStore: GRDBUserDataStore) {
        let cacheService = GRDBSpatialCacheMaintenanceService()
        let resolvePointOfInterestByKey: @MainActor (String) async -> POI? = { key in
            cacheService.resolvedPointOfInterest(byKey: key)
        }

        self.routeStorage = GRDBRouteStorageService(
            store: userDataStore,
            resolvePointOfInterestByKey: resolvePointOfInterestByKey
        )
        self.referenceStorage = GRDBReferenceStorageService(
            store: userDataStore,
            mirror: cacheService,
            resolvePointOfInterestByKey: resolvePointOfInterestByKey
        )
        self.pointOfInterestStorage = GRDBPointOfInterestStorageService(cacheService: cacheService)
        self.spatialGraphRead = GRDBSpatialGraphReadService(store: userDataStore, cacheService: cacheService)
        self.cacheService = cacheService
    }

    func routes() async -> [Route] {
        await routeStorage.routes()
    }

    func route(byKey key: String) async -> Route? {
        await routeStorage.route(byID: key)
    }

    func routeMetadata(byKey key: String) async -> RouteReadMetadata? {
        await routeStorage.routeMetadata(byID: key)
    }

    func routeParameters(byKey key: String, context: RouteParameters.Context) async -> RouteParameters? {
        await routeStorage.routeParameters(byID: key, context: context)
    }

    func routeParametersForBackup() async -> [RouteParameters] {
        await routeStorage.routeParametersForBackup()
    }

    func routes(containingMarkerID markerID: String) async -> [Route] {
        await routeStorage.routes().filter { route in
            route.waypoints.contains { $0.markerId == markerID }
        }
    }

    func referenceEntity(byID id: String) async -> ReferenceEntity? {
        await referenceStorage.referenceEntity(byID: id)
    }

    func referenceCallout(byID id: String) async -> ReferenceCalloutReadData? {
        guard let marker = await referenceEntity(byID: id) else {
            return nil
        }

        let pointOfInterest = await resolvedPointOfInterest(for: marker)
        let name = marker.nickname ?? pointOfInterest.localizedName
        return ReferenceCalloutReadData(name: name, superCategory: pointOfInterest.superCategory)
    }

    func distanceToClosestLocation(forMarkerID id: String, from location: SSGeoLocation) async -> Double? {
        guard let marker = await referenceEntity(byID: id) else {
            return nil
        }

        let pointOfInterest = await resolvedPointOfInterest(for: marker)
        return pointOfInterest.distanceToClosestLocation(from: clLocation(from: location))
    }

    func referenceMetadata(byID id: String) async -> ReferenceReadMetadata? {
        guard let referenceEntity = await referenceEntity(byID: id) else {
            return nil
        }

        return ReferenceReadMetadata(id: referenceEntity.id, lastUpdatedDate: referenceEntity.lastUpdatedDate)
    }

    func referenceMetadata(byEntityKey key: String) async -> ReferenceReadMetadata? {
        guard let referenceEntity = await referenceEntity(byEntityKey: key) else {
            return nil
        }

        return ReferenceReadMetadata(id: referenceEntity.id, lastUpdatedDate: referenceEntity.lastUpdatedDate)
    }

    func markerParameters(byID id: String) async -> MarkerParameters? {
        guard let marker = await referenceEntity(byID: id) else {
            return nil
        }

        let resolvedMarker = await referenceEntity(byCoordinate: marker.coordinate) ?? marker
        return MarkerParameters(marker: resolvedMarker, markerID: id)
    }

    func markerParameters(byCoordinate coordinate: SSGeoCoordinate) async -> MarkerParameters? {
        guard let marker = await referenceEntity(byCoordinate: coordinate) else {
            return nil
        }

        return MarkerParameters(marker: marker)
    }

    func markerParameters(byEntityKey key: String) async -> MarkerParameters? {
        guard let marker = await referenceEntity(byEntityKey: key) else {
            return nil
        }

        return MarkerParameters(marker: marker)
    }

    func markerParametersForBackup() async -> [MarkerParameters] {
        await referenceStorage.markerParametersForBackup()
    }

    func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? {
        await referenceStorage.referenceEntity(byEntityKey: key)
    }

    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? {
        await referenceStorage.referenceEntity(byCoordinate: coordinate)
    }

    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? {
        await referenceStorage.referenceEntity(byGenericLocation: location)
    }

    func referenceEntities() async -> [ReferenceEntity] {
        await referenceStorage.referenceEntities()
    }

    func cachedAddressRecords() async -> [AddressCacheRecord] {
        await referenceStorage.cachedAddressRecords()
    }

    func recentlySelectedPOIs() async -> [POI] {
        await pointOfInterestStorage.recentlySelectedPointsOfInterest()
    }

    func referenceEntities(near coordinate: SSGeoCoordinate, rangeMeters: Double) async -> [ReferenceEntity] {
        await spatialGraphRead.markersNear(clCoordinate(from: coordinate), range: rangeMeters)
    }

    func poi(byKey key: String) async -> POI? {
        await pointOfInterestStorage.pointOfInterest(byKey: key)
    }

    func road(byKey key: String) async -> Road? {
        await spatialGraphRead.road(byKey: key)
    }

    func roadType(forKey key: String) async -> String? {
        await spatialGraphRead.roadType(forKey: key)
    }

    func roadIsRoundabout(forKey key: String) async -> Bool {
        await spatialGraphRead.roadIsRoundabout(forKey: key)
    }

    func roadCoordinates(forKey key: String) async -> [SSGeoCoordinate]? {
        await spatialGraphRead.roadCoordinates(forKey: key)?.map { coordinate in
            SSGeoCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
        }
    }

    func intersections(forRoadKey key: String) async -> [SoundscapeIOSData.Intersection] {
        await spatialGraphRead.intersections(forRoadKey: key)
    }

    func roads(forIntersectionKey key: String) async -> [Road] {
        await spatialGraphRead.roads(forIntersectionKey: key)
    }

    func tileSnapshots(around location: SSGeoLocation, radiusMeters: Double, zoomLevel: UInt) async -> [SpatialDataTileSnapshot] {
        await spatialGraphRead.tileSnapshots(around: clLocation(from: location), radius: radiusMeters, zoomLevel: zoomLevel)
    }

    func tiles(forDestinations: Bool, forReferences: Bool, at zoomLevel: UInt, destination: ReferenceEntity?) async -> Set<VectorTile> {
        cacheService.trackedTiles(
            at: zoomLevel,
            destinationCoordinate: forDestinations ? destination.map { clCoordinate(from: $0.coordinate) } : nil
        )
    }

    func genericLocations(near location: SSGeoLocation, rangeMeters: Double?) async -> [POI] {
        await spatialGraphRead.genericLocations(near: clLocation(from: location), range: rangeMeters)
    }
}

@MainActor
struct RealmSpatialWriteContract: SoundscapeIOSData.SpatialWriteContract {
    private let spatialRead: any SoundscapeIOSData.SpatialReadContract

    init(spatialRead: any SoundscapeIOSData.SpatialReadContract) {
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
                                              location: location.map { clCoordinate(from: $0) },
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
                                                using spatialRead: any SoundscapeIOSData.SpatialReadContract) async -> CLLocationCoordinate2D? {
        await Route.firstWaypointCoordinate(for: route.waypoints, using: spatialRead)
    }
}

@MainActor
struct RealmSpatialMaintenanceWriteContract: SoundscapeIOSData.SpatialMaintenanceWriteContract {
    private let spatialRead: any SoundscapeIOSData.SpatialReadContract
    private let cacheService: GRDBSpatialCacheMaintenanceService

    init(
        spatialRead: any SoundscapeIOSData.SpatialReadContract,
        cacheService: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()
    ) {
        self.spatialRead = spatialRead
        self.cacheService = cacheService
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

    func restoreCachedAddresses(_ addresses: [AddressCacheRecord]) async throws {
        do {
            try cacheService.storeCachedAddresses(addresses)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to restore cached addresses into GRDB: \(error)")
            throw RouteDataError.databaseError
        }
    }

    func cleanCorruptReferenceEntities() async throws {
        try await RealmReferenceEntity.cleanCorruptEntities(using: spatialRead)
    }

    private func resolveFirstWaypointCoordinate(for route: Route,
                                                using spatialRead: any SoundscapeIOSData.SpatialReadContract) async -> CLLocationCoordinate2D? {
        await Route.firstWaypointCoordinate(for: route.waypoints, using: spatialRead)
    }
}

@MainActor
private extension MarkerParameters {
    init?(marker: ReferenceEntity, markerID: String? = nil) {
        let entity = StorageServiceRegistry.resolvedPointOfInterest(byKey: marker.entityKey)
            ?? GenericLocation(ref: marker)
        self.init(entity: entity,
                  markerId: markerID ?? marker.id,
                  estimatedAddress: marker.estimatedAddress,
                  nickname: marker.nickname,
                  annotation: marker.annotation,
                  lastUpdatedDate: marker.lastUpdatedDate)
    }
}

@MainActor
private func resolvedPointOfInterest(for marker: ReferenceEntity) async -> POI {
    if let entityKey = marker.entityKey,
       let pointOfInterest = await StorageServiceRegistry.pointsOfInterest.pointOfInterest(byKey: entityKey) {
        return pointOfInterest
    }

    return GenericLocation(ref: marker)
}

private func clCoordinate(from coordinate: SSGeoCoordinate) -> CLLocationCoordinate2D {
    CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude)
}

private func clLocation(from location: SSGeoLocation) -> CLLocation {
    CLLocation(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
}
