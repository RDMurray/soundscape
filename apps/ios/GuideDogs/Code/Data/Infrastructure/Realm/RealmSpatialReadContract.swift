//
//  RealmSpatialReadContract.swift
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
struct GRDBSpatialReadContract: SpatialReadContract {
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

    func routeMetadata(byKey key: String) async -> SSDataContracts.RouteReadMetadata? {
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

    func referenceCallout(byID id: String) async -> SSDataContracts.ReferenceCalloutReadData? {
        guard let marker = await referenceEntity(byID: id) else {
            return nil
        }

        return SSDataContracts.ReferenceCalloutReadData(name: marker.name, superCategory: marker.getPOI().superCategory)
    }

    func distanceToClosestLocation(forMarkerID id: String, from location: SSGeoLocation) async -> Double? {
        guard let marker = await referenceEntity(byID: id) else {
            return nil
        }

        return marker.distanceToClosestLocation(from: location.clLocation)
    }

    func referenceMetadata(byID id: String) async -> SSDataContracts.ReferenceReadMetadata? {
        guard let referenceEntity = await referenceEntity(byID: id) else {
            return nil
        }

        return SSDataContracts.ReferenceReadMetadata(id: referenceEntity.id, lastUpdatedDate: referenceEntity.lastUpdatedDate)
    }

    func referenceMetadata(byEntityKey key: String) async -> SSDataContracts.ReferenceReadMetadata? {
        guard let referenceEntity = await referenceEntity(byEntityKey: key) else {
            return nil
        }

        return SSDataContracts.ReferenceReadMetadata(id: referenceEntity.id, lastUpdatedDate: referenceEntity.lastUpdatedDate)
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

    func cachedAddressRecords() async -> [SSDataContracts.AddressCacheRecord] {
        await referenceStorage.cachedAddressRecords()
    }

    func recentlySelectedPOIs() async -> [POI] {
        await pointOfInterestStorage.recentlySelectedPointsOfInterest()
    }

    func referenceEntities(near coordinate: SSGeoCoordinate, rangeMeters: Double) async -> [ReferenceEntity] {
        await spatialGraphRead.markersNear(coordinate.clCoordinate, range: rangeMeters)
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
        await spatialGraphRead.roadCoordinates(forKey: key)?.map(\.ssGeoCoordinate)
    }

    func intersections(forRoadKey key: String) async -> [SoundscapeIOSData.Intersection] {
        await spatialGraphRead.intersections(forRoadKey: key)
    }

    func roads(forIntersectionKey key: String) async -> [Road] {
        await spatialGraphRead.roads(forIntersectionKey: key)
    }

    func tileSnapshots(around location: SSGeoLocation, radiusMeters: Double, zoomLevel: UInt) async -> [SpatialDataTileSnapshot] {
        await spatialGraphRead.tileSnapshots(around: location.clLocation, radius: radiusMeters, zoomLevel: zoomLevel)
    }

    func tiles(forDestinations: Bool, forReferences: Bool, at zoomLevel: UInt, destination: ReferenceEntity?) async -> Set<VectorTile> {
        cacheService.trackedTiles(
            at: zoomLevel,
            destinationCoordinate: forDestinations ? destination?.coordinate.clCoordinate : nil
        )
    }

    func genericLocations(near location: SSGeoLocation, rangeMeters: Double?) async -> [POI] {
        await spatialGraphRead.genericLocations(near: location.clLocation, range: rangeMeters)
    }
}

@MainActor
private extension MarkerParameters {
    init?(marker: ReferenceEntity, markerID: String? = nil) {
        self.init(entity: marker.getPOI(),
                  markerId: markerID ?? marker.id,
                  estimatedAddress: marker.estimatedAddress,
                  nickname: marker.nickname,
                  annotation: marker.annotation,
                  lastUpdatedDate: marker.lastUpdatedDate)
    }
}
