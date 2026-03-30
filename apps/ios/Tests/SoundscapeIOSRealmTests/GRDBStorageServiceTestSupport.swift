// Copyright (c) Soundscape Community Contributers.

import Foundation
import SSDataDomain

@testable import SoundscapeIOSRealm

@MainActor
struct GRDBStorageServiceTestSupport {
    let cacheService: GRDBSpatialCacheMaintenanceService
    let cacheReadService: GRDBSpatialCacheReadService
    let pointOfInterestStorage: GRDBPointOfInterestStorageService
    let routeStorage: GRDBRouteStorageService
    let referenceStorage: GRDBReferenceStorageService
    let spatialGraphRead: GRDBSpatialGraphReadService
}

@MainActor
func makeGRDBStorageServiceTestSupport(
    store: GRDBUserDataStore,
    cacheService: GRDBSpatialCacheMaintenanceService,
    resolvePointOfInterestByKeyOverride: (@MainActor (String) async -> POI?)? = nil
) -> GRDBStorageServiceTestSupport {
    let cacheReadService = GRDBSpatialCacheReadService(cacheService: cacheService)
    let estimatedAddressService = GRDBEstimatedAddressService(
        cacheReadService: cacheReadService,
        cacheService: cacheService,
        reverseGeocode: GRDBEstimatedAddressService.liveReverseGeocode
    )
    let pointOfInterestStorage = GRDBPointOfInterestStorageService(
        cacheReadService: cacheReadService,
        cacheService: cacheService,
        estimatedAddressService: estimatedAddressService
    )
    let resolvePointOfInterestByKey: @MainActor (String) async -> POI? = resolvePointOfInterestByKeyOverride ?? { key in
        await pointOfInterestStorage.pointOfInterest(byKey: key)
    }

    var routeStorage: GRDBRouteStorageService!
    var referenceStorage: GRDBReferenceStorageService!

    routeStorage = GRDBRouteStorageService(
        store: store,
        resolvePointOfInterestByKey: resolvePointOfInterestByKey,
        markerParametersByID: { markerID in
            await referenceStorage.markerParameters(byID: markerID)
        },
        persistedWaypointMarkerID: { waypoint in
            try await referenceStorage.persistedWaypointMarkerID(for: waypoint)
        }
    )
    referenceStorage = GRDBReferenceStorageService(
        store: store,
        cacheReadService: cacheReadService,
        cacheService: cacheService,
        resolvePointOfInterestByKey: resolvePointOfInterestByKey,
        updateWaypointInAllRoutesForMarkerID: { markerID in
            try await routeStorage.updateWaypointInAllRoutes(markerId: markerID)
        },
        removeWaypointFromAllRoutesForMarkerID: { markerID in
            try await routeStorage.removeWaypointFromAllRoutes(markerId: markerID)
        }
    )

    return GRDBStorageServiceTestSupport(
        cacheService: cacheService,
        cacheReadService: cacheReadService,
        pointOfInterestStorage: pointOfInterestStorage,
        routeStorage: routeStorage,
        referenceStorage: referenceStorage,
        spatialGraphRead: GRDBSpatialGraphReadService(store: store, cacheReadService: cacheReadService)
    )
}

func makeIsolatedCacheDatabaseURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("sqlite")
}
