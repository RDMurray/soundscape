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
    public struct DefaultContracts {
        public let spatialRead: any SpatialReadContract
        public let spatialWrite: any SpatialWriteContract
        public let spatialMaintenanceWrite: any SpatialMaintenanceWriteContract
    }

    public struct RuntimeIntegration {
        public var debugCurrentUserLocation: () -> CLLocation?

        public var routeCurrentUserLocation: () -> CLLocation?
        public var activeRouteDatabaseID: () -> String?
        public var deactivateActiveBehavior: () -> Void
        public var storeRouteInCloud: (Route) -> Void
        public var updateRouteInCloud: (Route) -> Void
        public var removeRouteFromCloud: (Route) -> Void
        public var currentMotionActivityRawValue: () -> String
        public var didAddRoute: (String) -> Void
        public var didUpdateRoute: (String) -> Void
        public var didDeleteRoute: (String) -> Void

        public var didPreventMultipleIntersectionRepresentation: (Int) -> Void
        public var didMissGeocodeCoordinateResults: () -> Void
        public var support: RealmBackendSupportRuntime.Integration

        public var updateReferenceInCloud: (MarkerParameters) -> Void
        public var removeReferenceFromCloud: (String) -> Void
        public var didAddReferenceEntity: (String, ReferenceEntityRuntime.AddedTelemetryType?, Bool, String?, Bool) -> Void
        public var didUpdateReferenceEntity: (String, Bool, String?) -> Void
        public var notifyReferenceEntityUpdated: (String) -> Void
        public var notifyReferenceEntityRemoved: (String) -> Void
        public var didRemoveReferenceEntity: (String) -> Void
        public var setDestinationTemporaryIfMatchingID: (String) throws -> Bool
        public var clearDestinationForCacheReset: () async throws -> Void
        public var removeCalloutHistoryForMarkerID: (String) -> Void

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
                    support: RealmBackendSupportRuntime.Integration,
                    updateReferenceInCloud: @escaping (MarkerParameters) -> Void,
                    removeReferenceFromCloud: @escaping (String) -> Void,
                    didAddReferenceEntity: @escaping (String, ReferenceEntityRuntime.AddedTelemetryType?, Bool, String?, Bool) -> Void,
                    didUpdateReferenceEntity: @escaping (String, Bool, String?) -> Void,
                    notifyReferenceEntityUpdated: @escaping (String) -> Void,
                    notifyReferenceEntityRemoved: @escaping (String) -> Void,
                    didRemoveReferenceEntity: @escaping (String) -> Void,
                    setDestinationTemporaryIfMatchingID: @escaping (String) throws -> Bool,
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

        RealmBackendSupportRuntime.configure(with: integration.support)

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
                    integration.didAddReferenceEntity(id, type, includesAnnotation, context, notify)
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
                    try integration.setDestinationTemporaryIfMatchingID(id)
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
