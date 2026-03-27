//
//  StorageServiceRegistry.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import CoreLocation
import struct SSDataContracts.AddressCacheRecord
import SoundscapeIOSData

@MainActor
private struct StorageServiceDefaults {
    let resolvedPointOfInterestByKey: (String) -> POI?
    let resolvedIntersectionsForRoadKey: (String) -> [Intersection]
    let resolvedRoadsForIntersectionKey: (String) -> [Road]
    let spatialGraphReadFactory: () -> any SpatialGraphReadService
    let routeStorageFactory: () -> any RouteStorageService
    let referenceStorageFactory: () -> any ReferenceStorageService
    let pointOfInterestStorageFactory: () -> any PointOfInterestStorageService
    let reversedRouteFactory: (Route) async throws -> Route?
}

@MainActor
enum StorageServiceRegistry {
    nonisolated(unsafe) private static var installedSpatialCache: (any SpatialCacheMaintenanceService)?

    private static var loadedSpatialContext: SpatialDataContext? {
        UIRuntimeProviderRegistry.providers.uiSpatialDataContext() as? SpatialDataContext
    }

    private static var installedDefaults: StorageServiceDefaults?

    static func installDefaults(
        spatialCache: any SpatialCacheMaintenanceService,
        resolvedPointOfInterestByKey: @escaping (String) -> POI?,
        resolvedIntersectionsForRoadKey: @escaping (String) -> [Intersection],
        resolvedRoadsForIntersectionKey: @escaping (String) -> [Road],
        spatialGraphReadFactory: @escaping () -> any SpatialGraphReadService,
        routeStorageFactory: @escaping () -> any RouteStorageService,
        referenceStorageFactory: @escaping () -> any ReferenceStorageService,
        pointOfInterestStorageFactory: @escaping () -> any PointOfInterestStorageService,
        reversedRouteFactory: @escaping (Route) async throws -> Route?
    ) {
        installedSpatialCache = spatialCache
        installedDefaults = StorageServiceDefaults(
            resolvedPointOfInterestByKey: resolvedPointOfInterestByKey,
            resolvedIntersectionsForRoadKey: resolvedIntersectionsForRoadKey,
            resolvedRoadsForIntersectionKey: resolvedRoadsForIntersectionKey,
            spatialGraphReadFactory: spatialGraphReadFactory,
            routeStorageFactory: routeStorageFactory,
            referenceStorageFactory: referenceStorageFactory,
            pointOfInterestStorageFactory: pointOfInterestStorageFactory,
            reversedRouteFactory: reversedRouteFactory
        )
    }

    static func resetForTesting() {
        installedDefaults = nil
        installedSpatialCache = nil
    }

    static var spatialGraphRead: any SpatialGraphReadService {
        requireInstalledDefaults().spatialGraphReadFactory()
    }

    nonisolated static var spatialCache: any SpatialCacheMaintenanceService {
        guard let installedSpatialCache else {
            preconditionFailure("StorageServiceRegistry spatial cache was used before installation")
        }

        return installedSpatialCache
    }

    static var routes: any RouteStorageService {
        requireInstalledDefaults().routeStorageFactory()
    }

    static var references: any ReferenceStorageService {
        requireInstalledDefaults().referenceStorageFactory()
    }

    static var pointsOfInterest: any PointOfInterestStorageService {
        requireInstalledDefaults().pointOfInterestStorageFactory()
    }

    static func resolvedPointOfInterest(byKey key: String?) -> POI? {
        guard let key else {
            return nil
        }

        return loadedSpatialContext?.loadedPointOfInterest(byKey: key)
            ?? requireInstalledDefaults().resolvedPointOfInterestByKey(key)
    }

    static func resolvedIntersections(forRoadKey key: String) -> [Intersection] {
        let loadedIntersections = loadedSpatialContext?.loadedIntersections(forRoadKey: key) ?? []
        return loadedIntersections.isEmpty
            ? requireInstalledDefaults().resolvedIntersectionsForRoadKey(key)
            : loadedIntersections
    }

    static func resolvedRoads(forIntersectionKey key: String) -> [Road] {
        let loadedRoads = loadedSpatialContext?.loadedRoads(forIntersectionKey: key) ?? []
        return loadedRoads.isEmpty
            ? requireInstalledDefaults().resolvedRoadsForIntersectionKey(key)
            : loadedRoads
    }

    static func createReversedRoute(from route: Route) async throws -> Route? {
        try await requireInstalledDefaults().reversedRouteFactory(route)
    }

    private static func requireInstalledDefaults() -> StorageServiceDefaults {
        guard let installedDefaults else {
            preconditionFailure("StorageServiceRegistry defaults were used before installation")
        }

        return installedDefaults
    }
}

extension StorageListSortOrder {
    init(_ sortStyle: SortStyle) {
        switch sortStyle {
        case .alphanumeric:
            self = .alphanumeric
        case .distance:
            self = .distance
        }
    }
}
