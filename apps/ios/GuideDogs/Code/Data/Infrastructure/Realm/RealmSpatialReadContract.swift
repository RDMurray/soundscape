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
    private let userDataStore: GRDBUserDataStore

    init(userDataStore: GRDBUserDataStore) {
        self.userDataStore = userDataStore
    }

    func routes() async -> [Route] {
        do {
            return try userDataStore.routes()
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load routes from GRDB: \(error)")
            return []
        }
    }

    func route(byKey key: String) async -> Route? {
        do {
            return try userDataStore.route(byID: key)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load route \(key) from GRDB: \(error)")
            return nil
        }
    }

    func routeMetadata(byKey key: String) async -> SSDataContracts.RouteReadMetadata? {
        guard let route = await route(byKey: key) else {
            return nil
        }

        return SSDataContracts.RouteReadMetadata(id: route.id, lastUpdatedDate: route.lastUpdatedDate)
    }

    func routeParameters(byKey key: String, context: RouteParameters.Context) async -> RouteParameters? {
        guard let route = await route(byKey: key) else {
            return nil
        }

        return await RouteParameters(route: route, context: context, using: self)
    }

    func routeParametersForBackup() async -> [RouteParameters] {
        var parameters: [RouteParameters] = []

        for route in await routes() {
            if let routeParameters = await RouteParameters(route: route, context: .backup, using: self) {
                parameters.append(routeParameters)
            }
        }

        return parameters
    }

    func routes(containingMarkerID markerID: String) async -> [Route] {
        do {
            return try userDataStore.routes(containingMarkerID: markerID)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load routes containing marker \(markerID) from GRDB: \(error)")
            return []
        }
    }

    func referenceEntity(byID id: String) async -> ReferenceEntity? {
        do {
            return try userDataStore.referenceEntity(byID: id)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load reference entity by ID from GRDB: \(error)")
            return nil
        }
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
        do {
            return try userDataStore.referenceEntity(byEntityKey: key)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load reference entity by entity key from GRDB: \(error)")
            return nil
        }
    }

    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? {
        do {
            return try userDataStore.referenceEntity(byCoordinate: coordinate)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load reference entity by coordinate from GRDB: \(error)")
            return nil
        }
    }

    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? {
        do {
            return try userDataStore.referenceEntity(byGenericLocation: location)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load reference entity by generic location from GRDB: \(error)")
            return nil
        }
    }

    func referenceEntities() async -> [ReferenceEntity] {
        do {
            return try userDataStore.referenceEntities()
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load reference entities from GRDB: \(error)")
            return []
        }
    }

    func cachedAddressRecords() async -> [SSDataContracts.AddressCacheRecord] {
        mirror.resolvedCachedAddressRecords()
    }

    func recentlySelectedPOIs() async -> [POI] {
        mirror.recentlySelectedPointsOfInterest()
    }

    func referenceEntities(near coordinate: SSGeoCoordinate, rangeMeters: Double) async -> [ReferenceEntity] {
        do {
            return try userDataStore.referenceEntities(near: coordinate, rangeMeters: rangeMeters, isTemp: false)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load nearby reference entities from GRDB: \(error)")
            return []
        }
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
        do {
            var tiles: Set<VectorTile> = []

            if forReferences {
                let references = try userDataStore.referenceEntities()
                tiles.formUnion(
                    references.map {
                        VectorTile(
                            latitude: $0.coordinate.latitude,
                            longitude: $0.coordinate.longitude,
                            zoom: zoomLevel
                        )
                    }
                )
            }

            if forDestinations, let destination {
                tiles.insert(
                    VectorTile(
                        latitude: destination.coordinate.latitude,
                        longitude: destination.coordinate.longitude,
                        zoom: zoomLevel
                    )
                )
            }

            return tiles
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load tracked tiles from GRDB: \(error)")
            return []
        }
    }

    func genericLocations(near location: SSGeoLocation, rangeMeters: Double?) async -> [POI] {
        do {
            return try userDataStore.genericLocations(near: location, rangeMeters: rangeMeters)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load generic locations from GRDB: \(error)")
            return []
        }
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
