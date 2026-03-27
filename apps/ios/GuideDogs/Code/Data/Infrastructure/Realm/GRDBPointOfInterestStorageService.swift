//
//  GRDBPointOfInterestStorageService.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import CoreLocation
import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSData

@MainActor
public struct GRDBSpatialGraphReadService: SpatialGraphReadService {
    private let store: GRDBUserDataStore
    private let cacheService: GRDBSpatialCacheMaintenanceService

    public init(
        store: GRDBUserDataStore,
        cacheService: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()
    ) {
        self.store = store
        self.cacheService = cacheService
    }

    public func pointOfInterest(byKey key: String?) async -> POI? {
        guard let key else {
            return nil
        }

        return cacheService.resolvedPointOfInterest(byKey: key)
    }

    public func road(byKey key: String) async -> Road? {
        cacheService.resolvedRoad(byKey: key)
    }

    public func roadType(forKey key: String) async -> String? {
        cacheService.resolvedRoadType(forKey: key)
    }

    public func roadIsRoundabout(forKey key: String) async -> Bool {
        cacheService.resolvedRoadIsRoundabout(forKey: key)
    }

    public func intersections(forRoadKey key: String) async -> [SoundscapeIOSData.Intersection] {
        cacheService.resolvedIntersections(forRoadKey: key)
    }

    public func roads(forIntersectionKey key: String) async -> [Road] {
        cacheService.resolvedRoads(forIntersectionKey: key)
    }

    public func roadCoordinates(forKey key: String) async -> [CLLocationCoordinate2D]? {
        cacheService.resolvedRoadCoordinates(forKey: key)
    }

    public func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) async -> [ReferenceEntity] {
        do {
            return try store.referenceEntities(near: coordinate.ssGeoCoordinate, rangeMeters: range, isTemp: false)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load nearby reference entities from GRDB: \(error)")
            return []
        }
    }

    public func tileSnapshots(
        around location: CLLocation,
        radius: CLLocationDistance,
        zoomLevel: UInt
    ) async -> [SpatialDataTileSnapshot] {
        cacheService.resolvedTileSnapshots(for: VectorTile.tilesForRegion(location, radius: radius, zoom: zoomLevel))
    }

    public func genericLocations(near location: CLLocation, range: CLLocationDistance?) async -> [POI] {
        do {
            return try store.genericLocations(near: location.ssGeoLocation, rangeMeters: range)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load generic locations from GRDB: \(error)")
            return []
        }
    }
}

@MainActor
public struct GRDBPointOfInterestStorageService: PointOfInterestStorageService {
    private let cacheService: GRDBSpatialCacheMaintenanceService

    public init(cacheService: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()) {
        self.cacheService = cacheService
    }

    public func pointOfInterest(byKey key: String) async -> POI? {
        cacheService.resolvedPointOfInterest(byKey: key)
    }

    public func recentlySelectedPointsOfInterest() async -> [POI] {
        cacheService.recentlySelectedPointsOfInterest()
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

    public func markPointOfInterestSelected(entityKey: String) async throws {
        _ = try cacheService.persistPointOfInterestSelectionDate(forKey: entityKey)
    }

    public func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
        if let entity = location.entity {
            switch entity.source {
            case .osm:
                if let existingPOI = cacheService.resolvedPointOfInterest(byKey: entity.lookupInformation) {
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
}
