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
    init() {}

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
        SpatialDataCache.referenceEntityByKey(id)?.domainEntity
    }

    func referenceCallout(byID id: String) async -> SSDataContracts.ReferenceCalloutReadData? {
        guard let marker = SpatialDataCache.referenceEntityByKey(id) else {
            return nil
        }

        return SSDataContracts.ReferenceCalloutReadData(name: marker.name, superCategory: marker.getPOI().superCategory)
    }

    func distanceToClosestLocation(forMarkerID id: String, from location: SSGeoLocation) async -> Double? {
        guard let marker = SpatialDataCache.referenceEntityByKey(id) else {
            return nil
        }

        return marker.distanceToClosestLocation(from: location.clLocation)
    }

    func referenceMetadata(byID id: String) async -> SSDataContracts.ReferenceReadMetadata? {
        guard let referenceEntity = SpatialDataCache.referenceEntityByKey(id) else {
            return nil
        }

        return SSDataContracts.ReferenceReadMetadata(id: referenceEntity.id, lastUpdatedDate: referenceEntity.lastUpdatedDate)
    }

    func referenceMetadata(byEntityKey key: String) async -> SSDataContracts.ReferenceReadMetadata? {
        guard let referenceEntity = SpatialDataCache.referenceEntityByEntityKey(key) else {
            return nil
        }

        return SSDataContracts.ReferenceReadMetadata(id: referenceEntity.id, lastUpdatedDate: referenceEntity.lastUpdatedDate)
    }

    func markerParameters(byID id: String) async -> MarkerParameters? {
        guard let marker = SpatialDataCache.referenceEntityByKey(id) else {
            return nil
        }

        let resolvedMarker = SpatialDataCache.referenceEntityByLocation(marker.domainEntity.coordinate.clCoordinate)?.domainEntity
            ?? marker.domainEntity
        return MarkerParameters(marker: resolvedMarker, markerID: id)
    }

    func markerParameters(byCoordinate coordinate: SSGeoCoordinate) async -> MarkerParameters? {
        guard let marker = SpatialDataCache.referenceEntityByLocation(coordinate.clCoordinate) else {
            return nil
        }

        return MarkerParameters(marker: marker.domainEntity)
    }

    func markerParameters(byEntityKey key: String) async -> MarkerParameters? {
        guard let marker = SpatialDataCache.referenceEntityByEntityKey(key) else {
            return nil
        }

        return MarkerParameters(marker: marker.domainEntity)
    }

    func markerParametersForBackup() async -> [MarkerParameters] {
        SpatialDataCache.referenceEntities().compactMap { MarkerParameters(marker: $0.domainEntity) }
    }

    func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? {
        SpatialDataCache.referenceEntityByEntityKey(key)?.domainEntity
    }

    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? {
        SpatialDataCache.referenceEntityByLocation(coordinate.clCoordinate)?.domainEntity
    }

    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? {
        SpatialDataCache.referenceEntityByGenericLocation(location)?.domainEntity
    }

    func referenceEntities() async -> [ReferenceEntity] {
        SpatialDataCache.referenceEntities().map(\.domainEntity)
    }

    func cachedAddressRecords() async -> [SSDataContracts.AddressCacheRecord] {
        var records: [SSDataContracts.AddressCacheRecord] = []

        for reference in SpatialDataCache.referenceEntities() {
            guard let address = reference.getPOI() as? Address else {
                continue
            }

            let record = SSDataContracts.AddressCacheRecord(
                key: address.key,
                lastSelectedDate: address.lastSelectedDate,
                name: address.name,
                estimatedAddress: SSDataContracts.EstimatedAddressReadData(
                    addressLine: address.addressLine,
                    streetName: address.streetName,
                    subThoroughfare: nil
                ),
                coordinate: SSGeoCoordinate(latitude: address.latitude, longitude: address.longitude),
                centroidCoordinate: SSGeoCoordinate(
                    latitude: address.centroidLatitude,
                    longitude: address.centroidLongitude
                ),
                searchString: address.searchString
            )

            if records.contains(where: { $0.key == record.key }) == false {
                records.append(record)
            }
        }

        return records
    }

    func recentlySelectedPOIs() async -> [POI] {
        SpatialDataCache.recentlySelectedObjects()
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
        SpatialDataCache.referenceEntitiesNear(coordinate.clCoordinate, range: rangeMeters).map(\.domainEntity)
    }

    func poi(byKey key: String) async -> POI? {
        SpatialDataCache.searchByKey(key: key)
    }

    func tiles(forDestinations: Bool, forReferences: Bool, at zoomLevel: UInt, destination: ReferenceEntity?) async -> Set<VectorTile> {
        return SpatialDataCache.tiles(forDestinations: forDestinations,
                                      forReferences: forReferences,
                                      at: zoomLevel,
                                      destinationCoordinate: destination?.coordinate.clCoordinate)
    }

    func genericLocations(near location: SSGeoLocation, rangeMeters: Double?) async -> [POI] {
        SpatialDataCache.genericLocationsNear(location.clLocation, range: rangeMeters)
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
