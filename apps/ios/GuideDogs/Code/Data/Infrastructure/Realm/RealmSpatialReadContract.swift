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
struct RealmSpatialReadContract: SpatialReadContract {
    private let mirror = GRDBSpatialCacheMaintenanceService()
    private let userDataStore: GRDBUserDataStore?
    private let references = RealmReferenceQueryService()

    init(userDataStore: GRDBUserDataStore? = nil) {
        self.userDataStore = userDataStore
    }

    func routes() async -> [Route] {
        SpatialDataCache.routes()
    }

    func route(byKey key: String) async -> Route? {
        SpatialDataCache.routeByKey(key)
    }

    func routeMetadata(byKey key: String) async -> SSDataContracts.RouteReadMetadata? {
        guard let route = SpatialDataCache.routeByKey(key) else {
            return nil
        }

        return SSDataContracts.RouteReadMetadata(id: route.id, lastUpdatedDate: route.lastUpdatedDate)
    }

    func routeParameters(byKey key: String, context: RouteParameters.Context) async -> RouteParameters? {
        guard let route = SpatialDataCache.routeByKey(key) else {
            return nil
        }

        return await RouteParameters(route: route, context: context, using: self)
    }

    func routeParametersForBackup() async -> [RouteParameters] {
        var parameters: [RouteParameters] = []

        for route in SpatialDataCache.routes() {
            if let routeParameters = await RouteParameters(route: route, context: .backup, using: self) {
                parameters.append(routeParameters)
            }
        }

        return parameters
    }

    func routes(containingMarkerID markerID: String) async -> [Route] {
        SpatialDataCache.routesContaining(markerId: markerID)
    }

    func referenceEntity(byID id: String) async -> ReferenceEntity? {
        if let userDataStore,
           let reference = try? userDataStore.referenceEntity(byID: id) {
            return reference
        }

        return references.referenceEntity(byID: id)?.domainEntity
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
        await referenceEntities().compactMap { MarkerParameters(marker: $0) }
    }

    func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? {
        if let userDataStore,
           let reference = try? userDataStore.referenceEntity(byEntityKey: key) {
            return reference
        }

        return references.referenceEntity(byEntityKey: key)?.domainEntity
    }

    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? {
        if let userDataStore,
           let reference = try? userDataStore.referenceEntity(byCoordinate: coordinate) {
            return reference
        }

        return references.referenceEntity(byLocation: coordinate.clCoordinate)?.domainEntity
    }

    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? {
        if let userDataStore,
           let reference = try? userDataStore.referenceEntity(byGenericLocation: location) {
            return reference
        }

        return references.referenceEntity(byGenericLocation: location)?.domainEntity
    }

    func referenceEntities() async -> [ReferenceEntity] {
        let fallbackReferences = references.referenceEntities().map(\.domainEntity)
        guard let userDataStore,
              let storeReferences = try? userDataStore.referenceEntities() else {
            return fallbackReferences
        }

        return mergedReferences(preferred: storeReferences, fallback: fallbackReferences)
    }

    func cachedAddressRecords() async -> [SSDataContracts.AddressCacheRecord] {
        mirror.resolvedCachedAddressRecords()
    }

    func recentlySelectedPOIs() async -> [POI] {
        mirror.recentlySelectedPointsOfInterest()
    }

    func estimatedAddress(near location: SSGeoLocation) async -> SSDataContracts.EstimatedAddressReadData? {
        await withCheckedContinuation { continuation in
            SpatialDataCache.fetchEstimatedAddress(location: location.clLocation) { address in
                continuation.resume(returning: address.map {
                    SSDataContracts.EstimatedAddressReadData(addressLine: $0.addressLine,
                                             streetName: $0.streetName,
                                             subThoroughfare: $0.subThoroughfare)
                })
            }
        }
    }

    func referenceEntities(near coordinate: SSGeoCoordinate, rangeMeters: Double) async -> [ReferenceEntity] {
        let fallbackReferences = references.referenceEntities(near: coordinate.clCoordinate, range: rangeMeters).map(\.domainEntity)
        guard let userDataStore,
              let storeReferences = try? userDataStore.referenceEntities(near: coordinate, rangeMeters: rangeMeters, isTemp: false) else {
            return fallbackReferences
        }

        return mergedReferences(preferred: storeReferences, fallback: fallbackReferences)
    }

    func poi(byKey key: String) async -> POI? {
        mirror.resolvedPointOfInterest(byKey: key)
    }

    func road(byKey key: String) async -> Road? {
        mirror.resolvedRoad(byKey: key)
    }

    func roadType(forKey key: String) async -> String? {
        mirror.resolvedRoadType(forKey: key)
    }

    func roadIsRoundabout(forKey key: String) async -> Bool {
        mirror.resolvedRoadIsRoundabout(forKey: key)
    }

    func roadCoordinates(forKey key: String) async -> [SSGeoCoordinate]? {
        mirror.resolvedRoadCoordinates(forKey: key)?.map(\.ssGeoCoordinate)
    }

    func intersections(forRoadKey key: String) async -> [SoundscapeIOSData.Intersection] {
        mirror.resolvedIntersections(forRoadKey: key)
    }

    func roads(forIntersectionKey key: String) async -> [Road] {
        mirror.resolvedRoads(forIntersectionKey: key)
    }

    func tileSnapshots(around location: SSGeoLocation, radiusMeters: Double, zoomLevel: UInt) async -> [SpatialDataTileSnapshot] {
        mirror.resolvedTileSnapshots(for: VectorTile.tilesForRegion(location.clLocation, radius: radiusMeters, zoom: zoomLevel))
    }

    func tiles(forDestinations: Bool, forReferences: Bool, at zoomLevel: UInt, destination: ReferenceEntity?) async -> Set<VectorTile> {
        return SpatialDataCache.tiles(forDestinations: forDestinations,
                                      forReferences: forReferences,
                                      at: zoomLevel,
                                      destinationCoordinate: destination?.coordinate.clCoordinate)
    }

    func genericLocations(near location: SSGeoLocation, rangeMeters: Double?) async -> [POI] {
        let fallbackLocations = references.genericLocations(near: location.clLocation, range: rangeMeters)
        guard let userDataStore,
              let storeLocations = try? userDataStore.genericLocations(near: location, rangeMeters: rangeMeters) else {
            return fallbackLocations
        }

        return mergedPOIs(preferred: storeLocations, fallback: fallbackLocations)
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

private func mergedReferences(preferred: [ReferenceEntity], fallback: [ReferenceEntity]) -> [ReferenceEntity] {
    var referencesByID: [String: ReferenceEntity] = [:]
    referencesByID.reserveCapacity(preferred.count + fallback.count)

    for reference in fallback {
        referencesByID[reference.id] = reference
    }

    for reference in preferred {
        referencesByID[reference.id] = reference
    }

    return Array(referencesByID.values)
}

private func mergedPOIs(preferred: [POI], fallback: [POI]) -> [POI] {
    var pointsOfInterestByKey: [String: POI] = [:]
    pointsOfInterestByKey.reserveCapacity(preferred.count + fallback.count)

    for pointOfInterest in fallback {
        pointsOfInterestByKey[pointOfInterest.key] = pointOfInterest
    }

    for pointOfInterest in preferred {
        pointsOfInterestByKey[pointOfInterest.key] = pointOfInterest
    }

    return Array(pointsOfInterestByKey.values)
}
