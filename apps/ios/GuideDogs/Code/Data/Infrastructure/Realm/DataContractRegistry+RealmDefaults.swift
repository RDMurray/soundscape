//
//  DataContractRegistry+RealmDefaults.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import SSDataDomain
import SoundscapeIOSData
import SoundscapeIOSRealm

@MainActor
enum RealmAppBootstrap {
    static func prepareForLaunch(trackMigrationFailure: @escaping (String) -> Void) {
        RealmBackend.prepareForLaunch(trackMigrationFailure: trackMigrationFailure)
    }

    static func install(with context: AppContext) {
        let userDataStore = requireUserDataStore()
        StorageServiceRegistry.configureWithRealmDefaults(userDataStore: userDataStore)
        RealmBackend.install(with: .appContext(context))
    }
}

@MainActor
extension StorageServiceRegistry {
    static func configureWithRealmDefaults(
        userDataStore: GRDBUserDataStore
    ) {
        let cacheService = GRDBSpatialCacheMaintenanceService()
        let cacheReadService = GRDBSpatialCacheReadService(cacheService: cacheService)
        let estimatedAddressService = GRDBEstimatedAddressService(
            cacheReadService: cacheReadService,
            cacheService: cacheService,
            reverseGeocode: GRDBEstimatedAddressService.liveReverseGeocode
        )
        let pointOfInterestService = GRDBPointOfInterestStorageService(
            cacheReadService: cacheReadService,
            cacheService: cacheService,
            estimatedAddressService: estimatedAddressService
        )
        let graphReadService = GRDBSpatialGraphReadService(store: userDataStore, cacheReadService: cacheReadService)
        let loadedSpatialContext: @MainActor () -> SpatialDataContext? = {
            UIRuntimeProviderRegistry.providers.uiSpatialDataContext() as? SpatialDataContext
        }
        let resolvePointOfInterestByKey: @MainActor (String) async -> POI? = { key in
            await pointOfInterestService.pointOfInterest(byKey: key)
        }
        var routeService: GRDBRouteStorageService!
        var referenceService: GRDBReferenceStorageService!

        routeService = GRDBRouteStorageService(
            store: userDataStore,
            resolvePointOfInterestByKey: resolvePointOfInterestByKey,
            markerParametersByID: { markerID in
                await referenceService.markerParameters(byID: markerID)
            },
            persistedWaypointMarkerID: { waypoint in
                try await referenceService.persistedWaypointMarkerID(for: waypoint)
            }
        )
        referenceService = GRDBReferenceStorageService(
            store: userDataStore,
            cacheReadService: cacheReadService,
            cacheService: cacheService,
            resolvePointOfInterestByKey: resolvePointOfInterestByKey,
            updateWaypointInAllRoutesForMarkerID: { markerID in
                try await routeService.updateWaypointInAllRoutes(markerId: markerID)
            },
            removeWaypointFromAllRoutesForMarkerID: { markerID in
                try await routeService.removeWaypointFromAllRoutes(markerId: markerID)
            }
        )

        installDefaults(
            spatialCache: StorageSpatialCache(
                backingServiceType: GRDBSpatialCacheMaintenanceService.self,
                clearCacheFiles: cacheService.clearCacheFiles,
                tileFetchStatus: cacheService.tileFetchStatus(for:),
                storeFetchedTile: cacheService.storeFetchedTile(_:parsedData:etag:superCategories:),
                trackedTiles: cacheService.trackedTiles(at:destinationCoordinate:),
                refreshCachedTile: cacheService.refreshCachedTile(_:),
                expireCachedTiles: cacheService.expireCachedTiles,
                cachedTileETag: cacheService.cachedTileETag(for:)
            ),
            resolvedSpatialData: StorageResolvedSpatialData(
                pointOfInterestByKey: { key in
                    guard let key else {
                        return nil
                    }

                    return loadedSpatialContext()?.loadedPointOfInterest(byKey: key)
                        ?? cacheReadService.resolvedPointOfInterest(byKey: key)
                },
                intersectionsForRoadKey: { key in
                    let loadedIntersections = loadedSpatialContext()?.loadedIntersections(forRoadKey: key) ?? []
                    return loadedIntersections.isEmpty
                        ? cacheReadService.resolvedIntersections(forRoadKey: key)
                        : loadedIntersections
                },
                roadsForIntersectionKey: { key in
                    let loadedRoads = loadedSpatialContext()?.loadedRoads(forIntersectionKey: key) ?? []
                    return loadedRoads.isEmpty
                        ? cacheReadService.resolvedRoads(forIntersectionKey: key)
                        : loadedRoads
                }
            ),
            spatialGraphRead: StorageSpatialGraph(
                backingServiceType: GRDBSpatialGraphReadService.self,
                pointOfInterestByKey: graphReadService.pointOfInterest(byKey:),
                roadByKey: graphReadService.road(byKey:),
                roadTypeForKey: graphReadService.roadType(forKey:),
                roadIsRoundaboutForKey: graphReadService.roadIsRoundabout(forKey:),
                intersectionsForRoadKey: graphReadService.intersections(forRoadKey:),
                roadsForIntersectionKey: graphReadService.roads(forIntersectionKey:),
                roadCoordinatesForKey: graphReadService.roadCoordinates(forKey:),
                markersNearCoordinate: graphReadService.markersNear(_:range:),
                tileSnapshotsAroundLocation: graphReadService.tileSnapshots(around:radius:zoomLevel:),
                genericLocationsNearLocation: graphReadService.genericLocations(near:range:)
            ),
            routeStorage: StorageRoutes(
                backingServiceType: GRDBRouteStorageService.self,
                routes: routeService.routes,
                routeIDs: routeService.routeIDs(sortedBy:userLocation:),
                routeByID: routeService.route(byID:),
                routeMetadataByID: routeService.routeMetadata(byID:),
                routeParametersByID: routeService.routeParameters(byID:context:),
                routeParametersForRoute: routeService.routeParameters(for:context:),
                routeParametersForBackup: routeService.routeParametersForBackup,
                firstWaypointCoordinate: routeService.firstWaypointCoordinate(for:),
                containsRoute: routeService.containsRoute(id:),
                addRoute: routeService.addRoute(_:),
                updateRoute: routeService.updateRoute(id:with:),
                importRoute: routeService.importRoute(_:with:),
                importRouteFromCloud: routeService.importRouteFromCloud(_:),
                markRouteSelected: routeService.markRouteSelected(id:),
                deleteRoute: routeService.deleteRoute(id:),
                removeAllRoutes: routeService.removeAllRoutes,
                reversedRouteFactory: routeService.createReversedRoute(from:)
            ),
            referenceStorage: StorageReferences(
                backingServiceType: GRDBReferenceStorageService.self,
                referenceEntities: referenceService.referenceEntities,
                referenceEntityByID: referenceService.referenceEntity(byID:),
                referenceEntityByEntityKey: referenceService.referenceEntity(byEntityKey:),
                referenceEntityByCoordinate: referenceService.referenceEntity(byCoordinate:),
                referenceEntityByGenericLocation: referenceService.referenceEntity(byGenericLocation:),
                referenceMetadataByID: referenceService.referenceMetadata(byID:),
                markerParametersByID: referenceService.markerParameters(byID:),
                markerParametersForEntity: referenceService.markerParameters(for:),
                markerParametersForBackup: referenceService.markerParametersForBackup,
                cachedAddressRecords: referenceService.cachedAddressRecords,
                referenceMetadataExists: referenceService.referenceMetadataExists(id:),
                routeNamesContainingMarkerID: referenceService.routeNames(containingMarkerID:),
                addReferenceEntityByKey: referenceService.addReferenceEntity(entityKey:nickname:estimatedAddress:annotation:),
                addReferenceEntityLocation: referenceService.addReferenceEntity(location:nickname:estimatedAddress:annotation:),
                addTemporaryReferenceEntityByKey: referenceService.addTemporaryReferenceEntity(entityKey:estimatedAddress:),
                addTemporaryReferenceEntityLocation: referenceService.addTemporaryReferenceEntity(location:nickname:estimatedAddress:),
                updateReferenceEntity: referenceService.updateReferenceEntity(id:location:nickname:estimatedAddress:annotation:),
                importReferenceEntityFromCloud: referenceService.importReferenceEntityFromCloud(markerParameters:entity:),
                markReferenceEntitySelected: referenceService.markReferenceEntitySelected(id:),
                setReferenceEntityTemporary: referenceService.setReferenceEntityTemporary(id:temporary:),
                removeReferenceEntity: referenceService.removeReferenceEntity(id:),
                removeTemporaryReferenceEntities: referenceService.removeTemporaryReferenceEntities,
                removeAllReferenceEntities: referenceService.removeAllReferenceEntities,
                restoreCachedAddresses: referenceService.restoreCachedAddresses(_:),
                cleanCorruptReferenceEntities: referenceService.cleanCorruptReferenceEntities,
                clearNewReferenceEntitiesAndRoutes: referenceService.clearNewReferenceEntitiesAndRoutes
            ),
            pointOfInterestStorage: StoragePointsOfInterest(
                backingServiceType: GRDBPointOfInterestStorageService.self,
                pointOfInterestByKey: pointOfInterestService.pointOfInterest(byKey:),
                recentlySelectedPointsOfInterest: pointOfInterestService.recentlySelectedPointsOfInterest,
                estimatedAddressNearLocation: pointOfInterestService.estimatedAddress(near:),
                markPointOfInterestSelected: pointOfInterestService.markPointOfInterestSelected(entityKey:),
                materializePointOfInterest: pointOfInterestService.materializePointOfInterest(from:)
            )
        )
    }
}

@MainActor
private func requireUserDataStore() -> GRDBUserDataStore {
    do {
        let preparedUserDataStore = try RealmGRDBUserDataStore.openDefaultStore()
        _ = try RealmGRDBUserDataStore.importRealmUserDataIfNeeded(into: preparedUserDataStore)
        return preparedUserDataStore
    } catch {
        let message = "Unable to prepare required GRDB user-data store: \(error)"
        GDLogAppError(message)
        preconditionFailure(message)
    }
}

@MainActor
extension RealmBackend.RuntimeIntegration {
    static func appContext(_ context: AppContext) -> Self {
        Self(
            debugCurrentUserLocation: { [unowned context] in
                context.geolocationManager.location
            },
            routeCurrentUserLocation: { [unowned context] in
                context.geolocationManager.location
            },
            activeRouteDatabaseID: { [unowned context] in
                guard let routeGuidance = context.eventProcessor.activeBehavior as? RouteGuidance else {
                    return nil
                }

                guard case let .database(activeID) = routeGuidance.content.source else {
                    return nil
                }

                return activeID
            },
            deactivateActiveBehavior: { [unowned context] in
                context.eventProcessor.deactivateCustom()
            },
            storeRouteInCloud: { [unowned context] route in
                context.cloudKeyValueStore.store(route: route)
            },
            updateRouteInCloud: { [unowned context] route in
                context.cloudKeyValueStore.update(route: route)
            },
            removeRouteFromCloud: { [unowned context] route in
                context.cloudKeyValueStore.remove(route: route)
            },
            currentMotionActivityRawValue: { [unowned context] in
                context.motionActivityContext.currentActivity.rawValue
            },
            didAddRoute: { [unowned context] id in
                NotificationCenter.default.post(name: .routeAdded,
                                                object: Route.self,
                                                userInfo: [Route.Keys.id: id])
                GDATelemetry.track("routes.added",
                                   with: ["context": "none",
                                          "activity": context.motionActivityContext.currentActivity.rawValue])
            },
            didUpdateRoute: { [unowned context] id in
                NotificationCenter.default.post(name: .routeUpdated,
                                                object: Route.self,
                                                userInfo: [Route.Keys.id: id])
                GDATelemetry.track("routes.edited",
                                   with: ["activity": context.motionActivityContext.currentActivity.rawValue])
            },
            didDeleteRoute: { id in
                NotificationCenter.default.post(name: .routeDeleted,
                                                object: Route.self,
                                                userInfo: [Route.Keys.id: id])
                GDATelemetry.track("routes.removed")
            },
            support: .init(
                currentLocale: {
                    LocalizationContext.currentAppLocale
                },
                localizedString: { key, arguments in
                    LocalizationContext.localizedString(key, arguments: arguments.map(String.init(describing:)))
                },
                localizedStringExists: { key in
                    LocalizationContext.localizedStringExists(key, locale: LocalizationContext.currentAppLocale)
                },
                lowercasedWithCurrentLocale: { text in
                    text.lowercased(with: LocalizationContext.currentAppLocale)
                },
                isNetworkConnectionAvailable: { [unowned context] in
                    context.device.isNetworkConnectionAvailable
                },
                trackAppleGeocoderRateLimitExceeded: {
                    GDATelemetry.track("geocoder.apple.rate_limit_exceeded")
                },
                logAppInfo: { message in
                    GDLogAppInfo(message)
                },
                logAppError: { message in
                    GDLogAppError(message)
                },
                logSpatialDataError: { message in
                    GDLogSpatialDataError(message)
                },
                logIntersectionInfo: { message in
                    GDLogIntersectionInfo(message)
                },
                logIntersectionWarning: { message in
                    GDLogIntersectionWarn(message)
                },
                logIntersectionError: { message in
                    GDLogIntersectionError(message)
                }
            ),
            updateReferenceInCloud: { [unowned context] markerParameters in
                context.cloudKeyValueStore.update(markerParameters: markerParameters)
            },
            removeReferenceFromCloud: { [unowned context] markerID in
                context.cloudKeyValueStore.remove(referenceEntityID: markerID)
            },
            didAddReferenceEntity: { [unowned context] id, type, includesAnnotation, eventContext, notify in
                if let type {
                    GDATelemetry.track("markers.added",
                                       with: ["type": type,
                                              "includesAnnotation": String(includesAnnotation),
                                              "context": eventContext ?? "none"])
                    switch type {
                    case "address":
                        GDATelemetry.helper?.markerCountAddress += 1
                    case "poi":
                        GDATelemetry.helper?.markerCountPOI += 1
                    case "generic_location":
                        GDATelemetry.helper?.markerCountLocation += 1
                    default:
                        break
                    }

                    NSUserActivity(userAction: .saveMarker).becomeCurrent()
                }

                guard notify else {
                    return
                }

                context.eventProcessor.process(MarkerAddedEvent(id))
                NotificationCenter.default.post(name: .markerAdded,
                                                object: ReferenceEntity.self,
                                                userInfo: [ReferenceEntity.Keys.entityId: id])
            },
            didUpdateReferenceEntity: { id, includesAnnotation, eventContext in
                GDATelemetry.track("markers.edited",
                                   with: ["includesAnnotation": String(includesAnnotation),
                                          "context": eventContext ?? "none"])
                NotificationCenter.default.post(name: .markerUpdated,
                                                object: ReferenceEntity.self,
                                                userInfo: [ReferenceEntity.Keys.entityId: id])
            },
            notifyReferenceEntityUpdated: { id in
                NotificationCenter.default.post(name: .markerUpdated,
                                                object: ReferenceEntity.self,
                                                userInfo: [ReferenceEntity.Keys.entityId: id])
            },
            notifyReferenceEntityRemoved: { id in
                NotificationCenter.default.post(name: .markerRemoved,
                                                object: ReferenceEntity.self,
                                                userInfo: [ReferenceEntity.Keys.entityId: id])
            },
            didRemoveReferenceEntity: { id in
                GDATelemetry.track("markers.removed")
                GDATelemetry.helper?.markerCountRemoved += 1
                NotificationCenter.default.post(name: .markerRemoved,
                                                object: ReferenceEntity.self,
                                                userInfo: [ReferenceEntity.Keys.entityId: id])
            },
            setDestinationTemporaryIfMatchingID: { [unowned context] id in
                guard let destinationManager = context.spatialDataContext.destinationManager as? DestinationManager else {
                    return false
                }

                return try await destinationManager.setDestinationTemporaryIfMatchingID(id)
            },
            clearDestinationForCacheReset: { [unowned context] in
                try await context.spatialDataContext.destinationManager.clearDestinationAsync(logContext: "settings.clear_cache")
            },
            removeCalloutHistoryForMarkerID: { [unowned context] markerID in
                context.calloutHistory.remove { callout in
                    guard let poiCallout = callout as? POICallout else {
                        return false
                    }

                    return poiCallout.key == markerID
                }

                Task { @MainActor [context] in
                    guard let markerEntityKey = await StorageServiceRegistry.references.referenceEntity(byID: markerID)?.entityKey else {
                        return
                    }

                    context.calloutHistory.remove { callout in
                        guard let poiCallout = callout as? POICallout else {
                            return false
                        }

                        return poiCallout.key == markerEntityKey
                    }
                }
            }
        )
    }
}
