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
public struct RealmSpatialReadContract: SpatialReadContract {
    public init() {}

    public func routes() async -> [Route] {
        SpatialDataCache.routes()
    }

    public func route(byKey key: String) async -> Route? {
        SpatialDataCache.routeByKey(key)
    }

    public func routeMetadata(byKey key: String) async -> RouteReadMetadata? {
        guard let route = SpatialDataCache.routeByKey(key) else {
            return nil
        }

        return RouteReadMetadata(id: route.id, lastUpdatedDate: route.lastUpdatedDate)
    }

    public func routeParameters(byKey key: String, context: RouteParameters.Context) async -> RouteParameters? {
        guard let route = SpatialDataCache.routeByKey(key) else {
            return nil
        }

        return await RouteParameters(route: route, context: context, using: self)
    }

    public func routeParametersForBackup() async -> [RouteParameters] {
        var parameters: [RouteParameters] = []

        for route in SpatialDataCache.routes() {
            if let routeParameters = await RouteParameters(route: route, context: .backup, using: self) {
                parameters.append(routeParameters)
            }
        }

        return parameters
    }

    public func routes(containingMarkerID markerID: String) async -> [Route] {
        SpatialDataCache.routesContaining(markerId: markerID)
    }

    public func referenceEntity(byID id: String) async -> ReferenceEntity? {
        SpatialDataCache.referenceEntityByKey(id)?.domainEntity
    }

    public func referenceCallout(byID id: String) async -> ReferenceCalloutReadData? {
        guard let marker = SpatialDataCache.referenceEntityByKey(id) else {
            return nil
        }

        return ReferenceCalloutReadData(name: marker.name, superCategory: marker.getPOI().superCategory)
    }

    public func distanceToClosestLocation(forMarkerID id: String, from location: SSGeoLocation) async -> Double? {
        guard let marker = SpatialDataCache.referenceEntityByKey(id) else {
            return nil
        }

        return marker.distanceToClosestLocation(from: location.clLocation)
    }

    public func referenceMetadata(byID id: String) async -> ReferenceReadMetadata? {
        guard let referenceEntity = SpatialDataCache.referenceEntityByKey(id) else {
            return nil
        }

        return ReferenceReadMetadata(id: referenceEntity.id, lastUpdatedDate: referenceEntity.lastUpdatedDate)
    }

    public func referenceMetadata(byEntityKey key: String) async -> ReferenceReadMetadata? {
        guard let referenceEntity = SpatialDataCache.referenceEntityByEntityKey(key) else {
            return nil
        }

        return ReferenceReadMetadata(id: referenceEntity.id, lastUpdatedDate: referenceEntity.lastUpdatedDate)
    }

    public func markerParameters(byID id: String) async -> MarkerParameters? {
        guard let marker = SpatialDataCache.referenceEntityByKey(id) else {
            return nil
        }

        return MarkerParameters(marker: marker.domainEntity)
    }

    public func markerParameters(byCoordinate coordinate: SSGeoCoordinate) async -> MarkerParameters? {
        guard let marker = SpatialDataCache.referenceEntityByLocation(coordinate.clCoordinate) else {
            return nil
        }

        return MarkerParameters(marker: marker.domainEntity)
    }

    public func markerParameters(byEntityKey key: String) async -> MarkerParameters? {
        guard let marker = SpatialDataCache.referenceEntityByEntityKey(key) else {
            return nil
        }

        return MarkerParameters(marker: marker.domainEntity)
    }

    public func markerParametersForBackup() async -> [MarkerParameters] {
        SpatialDataCache.referenceEntities().compactMap { MarkerParameters(marker: $0.domainEntity) }
    }

    public func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? {
        SpatialDataCache.referenceEntityByEntityKey(key)?.domainEntity
    }

    public func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? {
        SpatialDataCache.referenceEntityByLocation(coordinate.clCoordinate)?.domainEntity
    }

    public func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? {
        SpatialDataCache.referenceEntityByGenericLocation(location)?.domainEntity
    }

    public func referenceEntities() async -> [ReferenceEntity] {
        SpatialDataCache.referenceEntities().map(\.domainEntity)
    }

    public func recentlySelectedPOIs() async -> [POI] {
        SpatialDataCache.recentlySelectedObjects()
    }

    public func estimatedAddress(near location: SSGeoLocation) async -> EstimatedAddressReadData? {
        await withCheckedContinuation { continuation in
            SpatialDataCache.fetchEstimatedAddress(location: location.clLocation) { address in
                continuation.resume(returning: address.map {
                    EstimatedAddressReadData(addressLine: $0.addressLine,
                                             streetName: $0.streetName,
                                             subThoroughfare: $0.subThoroughfare)
                })
            }
        }
    }

    public func referenceEntities(near coordinate: SSGeoCoordinate, rangeMeters: Double) async -> [ReferenceEntity] {
        SpatialDataCache.referenceEntitiesNear(coordinate.clCoordinate, range: rangeMeters).map(\.domainEntity)
    }

    public func poi(byKey key: String) async -> POI? {
        SpatialDataCache.searchByKey(key: key)
    }

    public func tiles(forDestinations: Bool, forReferences: Bool, at zoomLevel: UInt, destination: ReferenceEntity?) async -> Set<VectorTile> {
        return SpatialDataCache.tiles(forDestinations: forDestinations,
                                      forReferences: forReferences,
                                      at: zoomLevel,
                                      destinationCoordinate: destination?.coordinate.clCoordinate)
    }

    public func genericLocations(near location: SSGeoLocation, rangeMeters: Double?) async -> [POI] {
        SpatialDataCache.genericLocationsNear(location.clLocation, range: rangeMeters)
    }
}
