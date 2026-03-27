//
//  RealmSpatialGraphReadService.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import CoreLocation
import Foundation
import SSDataDomain
import SoundscapeIOSData

@MainActor
public struct RealmSpatialGraphReadService: SpatialGraphReadService {
    private let mirror: GRDBSpatialCacheMaintenanceService
    private let userDataStore: GRDBUserDataStore?
    private let references: RealmReferenceQueryService

    public init(
        mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService(),
        userDataStore: GRDBUserDataStore? = nil
    ) {
        self.mirror = mirror
        self.userDataStore = userDataStore
        self.references = RealmReferenceQueryService()
    }

    public func pointOfInterest(byKey key: String?) async -> POI? {
        guard let key else {
            return nil
        }

        return mirror.resolvedPointOfInterest(byKey: key)
    }

    public func road(byKey key: String) async -> Road? {
        mirror.resolvedRoad(byKey: key)
    }

    public func roadType(forKey key: String) async -> String? {
        mirror.resolvedRoadType(forKey: key)
    }

    public func roadIsRoundabout(forKey key: String) async -> Bool {
        mirror.resolvedRoadIsRoundabout(forKey: key)
    }

    public func intersections(forRoadKey key: String) async -> [SoundscapeIOSData.Intersection] {
        mirror.resolvedIntersections(forRoadKey: key)
    }

    public func roads(forIntersectionKey key: String) async -> [Road] {
        mirror.resolvedRoads(forIntersectionKey: key)
    }

    public func roadCoordinates(forKey key: String) async -> [CLLocationCoordinate2D]? {
        mirror.resolvedRoadCoordinates(forKey: key)
    }

    public func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) async -> [ReferenceEntity] {
        let fallbackMarkers = references.markersNear(coordinate, range: range)
        guard let userDataStore else {
            return fallbackMarkers
        }

        do {
            let storeMarkers = try userDataStore.referenceEntities(
                near: coordinate.ssGeoCoordinate,
                rangeMeters: range,
                isTemp: false
            )
            return mergedGraphReferences(preferred: storeMarkers, fallback: fallbackMarkers)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load nearby reference entities from GRDB: \(error)")
            return fallbackMarkers
        }
    }

    public func tileSnapshots(around location: CLLocation,
                              radius: CLLocationDistance,
                              zoomLevel: UInt) async -> [SpatialDataTileSnapshot] {
        mirror.resolvedTileSnapshots(for: VectorTile.tilesForRegion(location, radius: radius, zoom: zoomLevel))
    }

    public func genericLocations(near location: CLLocation, range: CLLocationDistance?) async -> [POI] {
        let fallbackLocations = references.genericLocations(near: location, range: range)
        guard let userDataStore else {
            return fallbackLocations
        }

        do {
            let storeLocations = try userDataStore.genericLocations(
                near: location.ssGeoLocation,
                rangeMeters: range
            )
            return mergedGraphPOIs(preferred: storeLocations, fallback: fallbackLocations)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load generic locations from GRDB: \(error)")
            return fallbackLocations
        }
    }
}

private func mergedGraphReferences(preferred: [ReferenceEntity], fallback: [ReferenceEntity]) -> [ReferenceEntity] {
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

private func mergedGraphPOIs(preferred: [POI], fallback: [POI]) -> [POI] {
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
