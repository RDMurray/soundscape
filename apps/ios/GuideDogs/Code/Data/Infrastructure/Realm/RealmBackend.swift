//
//  RealmBackend.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation
import SSDataContracts
import SSDataDomain

@MainActor
public enum RealmBackend {
    public enum AddedReferenceEntityType: String {
        case address
        case poi
        case genericLocation = "generic_location"
    }

    public struct DefaultContracts {
        public let spatialRead: any SpatialReadContract
        public let spatialWrite: any SpatialWriteContract
        public let spatialMaintenanceWrite: any SpatialMaintenanceWriteContract
    }

    public struct RuntimeSupport {
        let currentLocale: () -> Locale
        let localizedString: (String, [CVarArg]) -> String
        let localizedStringExists: (String) -> Bool
        let lowercasedWithCurrentLocale: (String) -> String
        let isNetworkConnectionAvailable: () -> Bool
        let trackAppleGeocoderRateLimitExceeded: () -> Void
        let logAppInfo: (String) -> Void
        let logAppError: (String) -> Void
        let logSpatialDataError: (String) -> Void
        let logIntersectionInfo: (String) -> Void
        let logIntersectionWarning: (String) -> Void
        let logIntersectionError: (String) -> Void

        public init(currentLocale: @escaping () -> Locale,
                    localizedString: @escaping (String, [CVarArg]) -> String,
                    localizedStringExists: @escaping (String) -> Bool,
                    lowercasedWithCurrentLocale: @escaping (String) -> String,
                    isNetworkConnectionAvailable: @escaping () -> Bool,
                    trackAppleGeocoderRateLimitExceeded: @escaping () -> Void,
                    logAppInfo: @escaping (String) -> Void,
                    logAppError: @escaping (String) -> Void,
                    logSpatialDataError: @escaping (String) -> Void,
                    logIntersectionInfo: @escaping (String) -> Void,
                    logIntersectionWarning: @escaping (String) -> Void,
                    logIntersectionError: @escaping (String) -> Void) {
            self.currentLocale = currentLocale
            self.localizedString = localizedString
            self.localizedStringExists = localizedStringExists
            self.lowercasedWithCurrentLocale = lowercasedWithCurrentLocale
            self.isNetworkConnectionAvailable = isNetworkConnectionAvailable
            self.trackAppleGeocoderRateLimitExceeded = trackAppleGeocoderRateLimitExceeded
            self.logAppInfo = logAppInfo
            self.logAppError = logAppError
            self.logSpatialDataError = logSpatialDataError
            self.logIntersectionInfo = logIntersectionInfo
            self.logIntersectionWarning = logIntersectionWarning
            self.logIntersectionError = logIntersectionError
        }
    }

    public struct RuntimeIntegration {
        let debugCurrentUserLocation: () -> CLLocation?

        let routeCurrentUserLocation: () -> CLLocation?
        let activeRouteDatabaseID: () -> String?
        let deactivateActiveBehavior: () -> Void
        let storeRouteInCloud: (Route) -> Void
        let updateRouteInCloud: (Route) -> Void
        let removeRouteFromCloud: (Route) -> Void
        let currentMotionActivityRawValue: () -> String
        let didAddRoute: (String) -> Void
        let didUpdateRoute: (String) -> Void
        let didDeleteRoute: (String) -> Void

        let didPreventMultipleIntersectionRepresentation: (Int) -> Void
        let didMissGeocodeCoordinateResults: () -> Void
        let support: RuntimeSupport

        let updateReferenceInCloud: (MarkerParameters) -> Void
        let removeReferenceFromCloud: (String) -> Void
        let didAddReferenceEntity: (String, AddedReferenceEntityType?, Bool, String?, Bool) -> Void
        let didUpdateReferenceEntity: (String, Bool, String?) -> Void
        let notifyReferenceEntityUpdated: (String) -> Void
        let notifyReferenceEntityRemoved: (String) -> Void
        let didRemoveReferenceEntity: (String) -> Void
        let setDestinationTemporaryIfMatchingID: (String) async throws -> Bool
        let clearDestinationForCacheReset: () async throws -> Void
        let removeCalloutHistoryForMarkerID: (String) -> Void

        public init(debugCurrentUserLocation: @escaping () -> CLLocation?,
                    routeCurrentUserLocation: @escaping () -> CLLocation?,
                    activeRouteDatabaseID: @escaping () -> String?,
                    deactivateActiveBehavior: @escaping () -> Void,
                    storeRouteInCloud: @escaping (Route) -> Void,
                    updateRouteInCloud: @escaping (Route) -> Void,
                    removeRouteFromCloud: @escaping (Route) -> Void,
                    currentMotionActivityRawValue: @escaping () -> String,
                    didAddRoute: @escaping (String) -> Void,
                    didUpdateRoute: @escaping (String) -> Void,
                    didDeleteRoute: @escaping (String) -> Void,
                    didPreventMultipleIntersectionRepresentation: @escaping (Int) -> Void,
                    didMissGeocodeCoordinateResults: @escaping () -> Void,
                    support: RuntimeSupport,
                    updateReferenceInCloud: @escaping (MarkerParameters) -> Void,
                    removeReferenceFromCloud: @escaping (String) -> Void,
                    didAddReferenceEntity: @escaping (String, AddedReferenceEntityType?, Bool, String?, Bool) -> Void,
                    didUpdateReferenceEntity: @escaping (String, Bool, String?) -> Void,
                    notifyReferenceEntityUpdated: @escaping (String) -> Void,
                    notifyReferenceEntityRemoved: @escaping (String) -> Void,
                    didRemoveReferenceEntity: @escaping (String) -> Void,
                    setDestinationTemporaryIfMatchingID: @escaping (String) async throws -> Bool,
                    clearDestinationForCacheReset: @escaping () async throws -> Void,
                    removeCalloutHistoryForMarkerID: @escaping (String) -> Void) {
            self.debugCurrentUserLocation = debugCurrentUserLocation
            self.routeCurrentUserLocation = routeCurrentUserLocation
            self.activeRouteDatabaseID = activeRouteDatabaseID
            self.deactivateActiveBehavior = deactivateActiveBehavior
            self.storeRouteInCloud = storeRouteInCloud
            self.updateRouteInCloud = updateRouteInCloud
            self.removeRouteFromCloud = removeRouteFromCloud
            self.currentMotionActivityRawValue = currentMotionActivityRawValue
            self.didAddRoute = didAddRoute
            self.didUpdateRoute = didUpdateRoute
            self.didDeleteRoute = didDeleteRoute
            self.didPreventMultipleIntersectionRepresentation = didPreventMultipleIntersectionRepresentation
            self.didMissGeocodeCoordinateResults = didMissGeocodeCoordinateResults
            self.support = support
            self.updateReferenceInCloud = updateReferenceInCloud
            self.removeReferenceFromCloud = removeReferenceFromCloud
            self.didAddReferenceEntity = didAddReferenceEntity
            self.didUpdateReferenceEntity = didUpdateReferenceEntity
            self.notifyReferenceEntityUpdated = notifyReferenceEntityUpdated
            self.notifyReferenceEntityRemoved = notifyReferenceEntityRemoved
            self.didRemoveReferenceEntity = didRemoveReferenceEntity
            self.setDestinationTemporaryIfMatchingID = setDestinationTemporaryIfMatchingID
            self.clearDestinationForCacheReset = clearDestinationForCacheReset
            self.removeCalloutHistoryForMarkerID = removeCalloutHistoryForMarkerID
        }
    }

    public static func prepareForLaunch(trackMigrationFailure: @escaping (String) -> Void) {
        RealmMigrationRuntime.configure(
            with: .init(trackMigrationFailure: { realmName in
                trackMigrationFailure(realmName)
            })
        )
        RealmMigrationTools.migrateIfNeeded()
    }

    public static func makeDefaultContracts() -> DefaultContracts {
        let spatialRead = RealmSpatialReadContract()

        return DefaultContracts(
            spatialRead: spatialRead,
            spatialWrite: RealmSpatialWriteContract(spatialRead: spatialRead),
            spatialMaintenanceWrite: RealmSpatialMaintenanceWriteContract(spatialRead: spatialRead)
        )
    }

    public static func install(with integration: RuntimeIntegration) {
        SpatialDataEntityDebugRuntime.configure(
            with: .init(
                currentUserLocation: {
                    integration.debugCurrentUserLocation()
                }
            )
        )

        RouteRuntime.configure(
            with: .init(
                currentUserLocation: {
                    integration.routeCurrentUserLocation()
                },
                activeRouteDatabaseID: {
                    integration.activeRouteDatabaseID()
                },
                deactivateActiveBehavior: {
                    integration.deactivateActiveBehavior()
                },
                storeRouteInCloud: { route in
                    integration.storeRouteInCloud(route)
                },
                updateRouteInCloud: { route in
                    integration.updateRouteInCloud(route)
                },
                removeRouteFromCloud: { route in
                    integration.removeRouteFromCloud(route)
                },
                currentMotionActivityRawValue: {
                    integration.currentMotionActivityRawValue()
                },
                didAddRoute: { id in
                    integration.didAddRoute(id)
                },
                didUpdateRoute: { id in
                    integration.didUpdateRoute(id)
                },
                didDeleteRoute: { id in
                    integration.didDeleteRoute(id)
                }
            )
        )

        IntersectionRuntime.configure(
            with: .init(
                didPreventMultipleIntersectionRepresentation: { count in
                    integration.didPreventMultipleIntersectionRepresentation(count)
                }
            )
        )

        RealmBackendSupportRuntime.configure(with: integration.support.backendIntegration)

        SpatialDataCacheRuntime.configure(
            with: .backendDefaults(
                didMissGeocodeCoordinateResults: {
                    integration.didMissGeocodeCoordinateResults()
                }
            )
        )

        ReferenceEntityRuntime.configure(
            with: .init(
                updateReferenceInCloud: { markerParameters in
                    integration.updateReferenceInCloud(markerParameters)
                },
                removeReferenceFromCloud: { markerID in
                    integration.removeReferenceFromCloud(markerID)
                },
                didAddReferenceEntity: { id, type, includesAnnotation, context, notify in
                    integration.didAddReferenceEntity(id,
                                                     type.flatMap { AddedReferenceEntityType(rawValue: $0.rawValue) },
                                                     includesAnnotation,
                                                     context,
                                                     notify)
                },
                didUpdateReferenceEntity: { id, includesAnnotation, context in
                    integration.didUpdateReferenceEntity(id, includesAnnotation, context)
                },
                notifyReferenceEntityUpdated: { id in
                    integration.notifyReferenceEntityUpdated(id)
                },
                notifyReferenceEntityRemoved: { id in
                    integration.notifyReferenceEntityRemoved(id)
                },
                didRemoveReferenceEntity: { id in
                    integration.didRemoveReferenceEntity(id)
                },
                setDestinationTemporaryIfMatchingID: { id in
                    try await integration.setDestinationTemporaryIfMatchingID(id)
                },
                clearDestinationForCacheReset: {
                    try await integration.clearDestinationForCacheReset()
                },
                removeCalloutHistoryForMarkerID: { markerID in
                    integration.removeCalloutHistoryForMarkerID(markerID)
                }
            )
        )
    }
}

private extension RealmBackend.RuntimeSupport {
    var backendIntegration: RealmBackendSupportRuntime.Integration {
        RealmBackendSupportRuntime.Integration(
            currentLocale: currentLocale,
            localizedString: localizedString,
            localizedStringExists: localizedStringExists,
            lowercasedWithCurrentLocale: lowercasedWithCurrentLocale,
            isNetworkConnectionAvailable: isNetworkConnectionAvailable,
            trackAppleGeocoderRateLimitExceeded: trackAppleGeocoderRateLimitExceeded,
            logAppInfo: logAppInfo,
            logAppError: logAppError,
            logSpatialDataError: logSpatialDataError,
            logIntersectionInfo: logIntersectionInfo,
            logIntersectionWarning: logIntersectionWarning,
            logIntersectionError: logIntersectionError
        )
    }
}
