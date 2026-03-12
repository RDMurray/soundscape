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
enum RealmBackend {
    struct DefaultContracts {
        let spatialRead: any SpatialReadContract
        let spatialWrite: any SpatialWriteContract
        let spatialMaintenanceWrite: any SpatialMaintenanceWriteContract
    }

    struct RuntimeIntegration {
        var debugCurrentUserLocation: () -> CLLocation?

        var routeCurrentUserLocation: () -> CLLocation?
        var activeRouteDatabaseID: () -> String?
        var deactivateActiveBehavior: () -> Void
        var storeRouteInCloud: (Route) -> Void
        var updateRouteInCloud: (Route) -> Void
        var removeRouteFromCloud: (Route) -> Void
        var currentMotionActivityRawValue: () -> String
        var didAddRoute: (String) -> Void
        var didUpdateRoute: (String) -> Void
        var didDeleteRoute: (String) -> Void

        var didPreventMultipleIntersectionRepresentation: (Int) -> Void
        var didMissGeocodeCoordinateResults: () -> Void
        var support: RealmBackendSupportRuntime.Integration

        var updateReferenceInCloud: (MarkerParameters) -> Void
        var removeReferenceFromCloud: (String) -> Void
        var didAddReferenceEntity: (String, ReferenceEntityRuntime.AddedTelemetryType?, Bool, String?, Bool) -> Void
        var didUpdateReferenceEntity: (String, Bool, String?) -> Void
        var notifyReferenceEntityUpdated: (String) -> Void
        var notifyReferenceEntityRemoved: (String) -> Void
        var didRemoveReferenceEntity: (String) -> Void
        var setDestinationTemporaryIfMatchingID: (String) throws -> Bool
        var clearDestinationForCacheReset: () async throws -> Void
        var removeCalloutHistoryForMarkerID: (String) -> Void
    }

    static func prepareForLaunch(trackMigrationFailure: @escaping (String) -> Void) {
        RealmMigrationRuntime.configure(
            with: .init(trackMigrationFailure: { realmName in
                trackMigrationFailure(realmName)
            })
        )
        RealmMigrationTools.migrateIfNeeded()
    }

    static func makeDefaultContracts() -> DefaultContracts {
        let spatialRead = RealmSpatialReadContract()

        return DefaultContracts(
            spatialRead: spatialRead,
            spatialWrite: RealmSpatialWriteContract(spatialRead: spatialRead),
            spatialMaintenanceWrite: RealmSpatialMaintenanceWriteContract(spatialRead: spatialRead)
        )
    }

    static func installDefaults() {
        let defaults = makeDefaultContracts()
        DataContractRegistry.installDefaults(
            spatialRead: defaults.spatialRead,
            spatialWriteFactory: { spatialRead in
                RealmSpatialWriteContract(spatialRead: spatialRead)
            },
            spatialMaintenanceWriteFactory: { spatialRead in
                RealmSpatialMaintenanceWriteContract(spatialRead: spatialRead)
            }
        )
    }

    static func install(with integration: RuntimeIntegration) {
        installDefaults()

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
