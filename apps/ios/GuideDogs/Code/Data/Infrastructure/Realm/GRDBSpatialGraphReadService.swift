//
//  GRDBSpatialGraphReadService.swift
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
public struct GRDBSpatialGraphReadService {
    private let store: GRDBUserDataStore
    private let cacheReadService: GRDBSpatialCacheReadService

    public init(
        store: GRDBUserDataStore,
        cacheService: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService(),
        cacheReadService: GRDBSpatialCacheReadService? = nil
    ) {
        self.store = store
        self.cacheReadService = cacheReadService ?? GRDBSpatialCacheReadService(cacheService: cacheService)
    }

    public func pointOfInterest(byKey key: String?) async -> POI? {
        guard let key else {
            return nil
        }

        return cacheReadService.resolvedPointOfInterest(byKey: key)
    }

    public func road(byKey key: String) async -> Road? {
        cacheReadService.resolvedRoad(byKey: key)
    }

    public func roadType(forKey key: String) async -> String? {
        cacheReadService.resolvedRoadType(forKey: key)
    }

    public func roadIsRoundabout(forKey key: String) async -> Bool {
        cacheReadService.resolvedRoadIsRoundabout(forKey: key)
    }

    public func intersections(forRoadKey key: String) async -> [SoundscapeIOSData.Intersection] {
        cacheReadService.resolvedIntersections(forRoadKey: key)
    }

    public func roads(forIntersectionKey key: String) async -> [Road] {
        cacheReadService.resolvedRoads(forIntersectionKey: key)
    }

    public func roadCoordinates(forKey key: String) async -> [CLLocationCoordinate2D]? {
        cacheReadService.resolvedRoadCoordinates(forKey: key)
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
        cacheReadService.resolvedTileSnapshots(for: VectorTile.tilesForRegion(location, radius: radius, zoom: zoomLevel))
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
