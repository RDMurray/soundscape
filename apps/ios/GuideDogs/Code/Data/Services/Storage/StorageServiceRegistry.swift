//
//  StorageServiceRegistry.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import CoreLocation
import struct SSDataContracts.AddressCacheRecord
import SoundscapeIOSData
import SoundscapeIOSRealm

@MainActor
private struct StorageServiceDefaults {
    let spatialGraphReadFactory: () -> any SpatialGraphReadService
    let routeStorageFactory: () -> any RouteStorageService
    let referenceStorageFactory: () -> any ReferenceStorageService
    let pointOfInterestStorageFactory: () -> any PointOfInterestStorageService
    let reversedRouteFactory: (Route) async throws -> Route?
}

@MainActor
enum StorageServiceRegistry {
    private static var loadedSpatialContext: SpatialDataContext? {
        UIRuntimeProviderRegistry.providers.uiSpatialDataContext() as? SpatialDataContext
    }

    private static var installedDefaults: StorageServiceDefaults?

    static func installDefaults(
        spatialGraphReadFactory: @escaping () -> any SpatialGraphReadService,
        routeStorageFactory: @escaping () -> any RouteStorageService,
        referenceStorageFactory: @escaping () -> any ReferenceStorageService,
        pointOfInterestStorageFactory: @escaping () -> any PointOfInterestStorageService,
        reversedRouteFactory: @escaping (Route) async throws -> Route?
    ) {
        installedDefaults = StorageServiceDefaults(
            spatialGraphReadFactory: spatialGraphReadFactory,
            routeStorageFactory: routeStorageFactory,
            referenceStorageFactory: referenceStorageFactory,
            pointOfInterestStorageFactory: pointOfInterestStorageFactory,
            reversedRouteFactory: reversedRouteFactory
        )
    }

    static func installContractBackedDefaults(
        spatialRead: any SpatialReadContract,
        spatialWrite: any SpatialWriteContract,
        spatialMaintenanceWrite: any SpatialMaintenanceWriteContract,
        cachedAddressRecords: @escaping () async -> [AddressCacheRecord] = { [] },
        restoreCachedAddresses: @escaping ([AddressCacheRecord]) async throws -> Void = { _ in }
    ) {
        installDefaults(
            spatialGraphReadFactory: {
                ContractBackedSpatialGraphReadService(spatialRead: spatialRead)
            },
            routeStorageFactory: {
                ContractBackedRouteStorageService(
                    spatialRead: spatialRead,
                    spatialWrite: spatialWrite,
                    spatialMaintenanceWrite: spatialMaintenanceWrite
                )
            },
            referenceStorageFactory: {
                ContractBackedReferenceStorageService(
                    spatialRead: spatialRead,
                    spatialWrite: spatialWrite,
                    spatialMaintenanceWrite: spatialMaintenanceWrite,
                    cachedAddressRecords: cachedAddressRecords,
                    restoreCachedAddresses: restoreCachedAddresses
                )
            },
            pointOfInterestStorageFactory: {
                ContractBackedPointOfInterestStorageService(
                    spatialRead: spatialRead,
                    spatialWrite: spatialWrite,
                    estimatedAddressResolver: { location in
                        await GRDBEstimatedAddressService().estimatedAddress(near: location)
                    },
                    materializePointOfInterest: { location in
                        try await PointOfInterestMaterializer.materialize(
                            from: location,
                            resolvePointOfInterestByKey: { key in
                                await spatialRead.poi(byKey: key)
                            }
                        )
                    }
                )
            },
            reversedRouteFactory: { route in
                try await Route.createReversedRoute(
                    from: route,
                    using: spatialRead,
                    spatialWrite: spatialWrite
                )
            }
        )
    }

    static func resetForTesting() {
        installedDefaults = nil
    }

    static var spatialGraphRead: any SpatialGraphReadService {
        requireInstalledDefaults().spatialGraphReadFactory()
    }

    nonisolated static var spatialCache: any SpatialCacheMaintenanceService {
        GRDBSpatialCacheMaintenanceService()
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

        return loadedSpatialContext?.loadedPointOfInterest(byKey: key) ?? RealmSpatialGraphResolver.pointOfInterest(byKey: key)
    }

    static func resolvedIntersections(forRoadKey key: String) -> [Intersection] {
        let loadedIntersections = loadedSpatialContext?.loadedIntersections(forRoadKey: key) ?? []
        return loadedIntersections.isEmpty ? RealmSpatialGraphResolver.intersections(forRoadKey: key) : loadedIntersections
    }

    static func resolvedRoads(forIntersectionKey key: String) -> [Road] {
        let loadedRoads = loadedSpatialContext?.loadedRoads(forIntersectionKey: key) ?? []
        return loadedRoads.isEmpty ? RealmSpatialGraphResolver.roads(forIntersectionKey: key) : loadedRoads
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
