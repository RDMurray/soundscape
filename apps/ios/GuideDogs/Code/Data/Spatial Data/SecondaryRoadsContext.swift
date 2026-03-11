//
//  SecondaryRoadsContext.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation
import SwiftUI

/// Represents secondary road types.
///
/// In road or intersection detection logic, this is be used to determine how to handle secondary roads,
/// such as to include or exclude specific types, like service roads or walking paths.
enum SecondaryRoadsContext {
    /// Represents the default secondary road types, such as walking paths.
    case standard
    
    /// Represents secondary road types applicable in an automotive state, such as walking paths and service roads.
    case automotive
    
    /// Represents all the secondary road types which are unnamed, such as walking paths, service roads and residential streets.
    case strict
}

extension SecondaryRoadsContext {
    
    private static var standardSecondaryRoadTypes = ["walking_path",
                                                     "bicycle_path",
                                                     "crossing",
                                                     "steps",
                                                     "merging_lane"]
    
    private static var automotiveSecondaryRoadTypes = standardSecondaryRoadTypes + ["road",
                                                                                    "service_road"]
    
    private static var strictSecondaryRoadTypes = automotiveSecondaryRoadTypes + ["residential_street",
                                                                                  "pedestrian_street"]
    
    /// A list of road types openscape considers secondary, depending on the context.
    var secondaryRoadTypes: [String] {
        switch self {
        case .standard:
            return SecondaryRoadsContext.standardSecondaryRoadTypes
        case .automotive:
            return SecondaryRoadsContext.automotiveSecondaryRoadTypes
        case .strict:
            return SecondaryRoadsContext.strictSecondaryRoadTypes
        }
    }
    
    /// A list of localized road names openscape considers secondary, depending on the context.
    var localizedSecondaryRoadNames: [String] {
        // Type -> localization key -> localized string
        // "walking_path" -> "osm.tag.walking_path" -> "Walking Path" (en-US)
        return secondaryRoadTypes.map { GDLocalizedString("osm.tag.\($0)") }
    }
    
}

@MainActor
enum SpatialSearchBootstrap { }

@MainActor
enum ReverseGeocoderLookup { }

@MainActor
enum SpatialPreviewSamples { }

@MainActor
enum SpatialPreviewEnvironment { }

enum SpatialDataMigration { }

extension SpatialSearchBootstrap {
    static func configureDefaults() {
        SpatialDataCacheRuntime.configureDefaults()
    }
}

extension ReverseGeocoderLookup {
    static func road(by key: String?) -> Road? {
        SpatialDataCacheRuntime.road(by: key)
    }

    static func poi(by key: String?) -> POI? {
        SpatialDataCacheRuntime.poi(by: key)
    }

    static func intersection(by key: String?) -> Intersection? {
        SpatialDataCacheRuntime.intersection(by: key)
    }

    static func fetchEstimatedAddress(for location: CLLocation, completion: @escaping (GeocodedAddress?) -> Void) {
        SpatialDataCacheRuntime.fetchEstimatedAddress(for: location, completion: completion)
    }
}

@MainActor
enum RouteRuntime {
    struct Integration {
        var currentUserLocation: () -> CLLocation?
        var activeRouteDatabaseID: () -> String?
        var deactivateActiveBehavior: () -> Void
        var storeRouteInCloud: (Route) -> Void
        var updateRouteInCloud: (Route) -> Void
        var removeRouteFromCloud: (Route) -> Void
        var currentMotionActivityRawValue: () -> String
        var didAddRoute: (String) -> Void
        var didUpdateRoute: (String) -> Void
        var didDeleteRoute: (String) -> Void

        static let unconfigured = Self(
            currentUserLocation: {
                RouteRuntime.debugAssertUnconfigured(#function)
                return nil
            },
            activeRouteDatabaseID: {
                RouteRuntime.debugAssertUnconfigured(#function)
                return nil
            },
            deactivateActiveBehavior: {
                RouteRuntime.debugAssertUnconfigured(#function)
            },
            storeRouteInCloud: { _ in
                RouteRuntime.debugAssertUnconfigured(#function)
            },
            updateRouteInCloud: { _ in
                RouteRuntime.debugAssertUnconfigured(#function)
            },
            removeRouteFromCloud: { _ in
                RouteRuntime.debugAssertUnconfigured(#function)
            },
            currentMotionActivityRawValue: {
                RouteRuntime.debugAssertUnconfigured(#function)
                return "unknown"
            },
            didAddRoute: { _ in
                RouteRuntime.debugAssertUnconfigured(#function)
            },
            didUpdateRoute: { _ in
                RouteRuntime.debugAssertUnconfigured(#function)
            },
            didDeleteRoute: { _ in
                RouteRuntime.debugAssertUnconfigured(#function)
            }
        )
    }

    private static var integration = Integration.unconfigured

    static func configure(with integration: Integration) {
        self.integration = integration
    }

    static func resetForTesting() {
        integration = .unconfigured
    }

    static func currentUserLocation() -> CLLocation? {
        integration.currentUserLocation()
    }

    static func activeRouteDatabaseID() -> String? {
        integration.activeRouteDatabaseID()
    }

    static func isRouteActive(id: String) -> Bool {
        activeRouteDatabaseID() == id
    }

    static func deactivateActiveBehavior() {
        integration.deactivateActiveBehavior()
    }

    static func storeRouteInCloud(_ route: Route) {
        integration.storeRouteInCloud(route)
    }

    static func updateRouteInCloud(_ route: Route) {
        integration.updateRouteInCloud(route)
    }

    static func removeRouteFromCloud(_ route: Route) {
        integration.removeRouteFromCloud(route)
    }

    static func currentMotionActivityRawValue() -> String {
        integration.currentMotionActivityRawValue()
    }

    static func didAddRoute(id: String) {
        integration.didAddRoute(id)
    }

    static func didUpdateRoute(id: String) {
        integration.didUpdateRoute(id)
    }

    static func didDeleteRoute(id: String) {
        integration.didDeleteRoute(id)
    }

    static func prepareForRouteMutationIfNeeded(id: String) {
        if isRouteActive(id: id) {
            deactivateActiveBehavior()
        }
    }

    static func didPersistAddedRoute(_ route: Route) {
        storeRouteInCloud(route)
        didAddRoute(id: route.id)
    }

    static func didPersistUpdatedRoute(_ route: Route) {
        updateRouteInCloud(route)
        didUpdateRoute(id: route.id)
    }

    static func willDeletePersistedRoute(_ route: Route) {
        prepareForRouteMutationIfNeeded(id: route.id)
        removeRouteFromCloud(route)
    }

    static func didDeletePersistedRoute(id: String) {
        didDeleteRoute(id: id)
    }

    nonisolated private static func debugAssertUnconfigured(_ method: StaticString) {
#if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            assertionFailure("RouteRuntime is unconfigured when calling \(method)")
        }
#endif
    }
}

@MainActor
enum ReferenceEntityRuntime {
    enum AddedTelemetryType: String {
        case address
        case poi
        case genericLocation = "generic_location"
    }

    enum RemovalPreparationResult: Equatable {
        case retainedAsTemporaryDestination
        case readyForDeletion
    }

    struct Integration {
        var updateReferenceInCloud: (MarkerParameters) -> Void
        var removeReferenceFromCloud: (String) -> Void
        var didAddReferenceEntity: (String, AddedTelemetryType?, Bool, String?, Bool) -> Void
        var didUpdateReferenceEntity: (String, Bool, String?) -> Void
        var notifyReferenceEntityUpdated: (String) -> Void
        var notifyReferenceEntityRemoved: (String) -> Void
        var didRemoveReferenceEntity: (String) -> Void
        var setDestinationTemporaryIfMatchingID: (String) throws -> Bool
        var clearDestinationForCacheReset: () async throws -> Void
        var removeCalloutHistoryForMarkerID: (String) -> Void

        static let unconfigured = Self(
            updateReferenceInCloud: { _ in
                ReferenceEntityRuntime.debugAssertUnconfigured(#function)
            },
            removeReferenceFromCloud: { _ in
                ReferenceEntityRuntime.debugAssertUnconfigured(#function)
            },
            didAddReferenceEntity: { _, _, _, _, _ in
                ReferenceEntityRuntime.debugAssertUnconfigured(#function)
            },
            didUpdateReferenceEntity: { _, _, _ in
                ReferenceEntityRuntime.debugAssertUnconfigured(#function)
            },
            notifyReferenceEntityUpdated: { _ in
                ReferenceEntityRuntime.debugAssertUnconfigured(#function)
            },
            notifyReferenceEntityRemoved: { _ in
                ReferenceEntityRuntime.debugAssertUnconfigured(#function)
            },
            didRemoveReferenceEntity: { _ in
                ReferenceEntityRuntime.debugAssertUnconfigured(#function)
            },
            setDestinationTemporaryIfMatchingID: { _ in
                ReferenceEntityRuntime.debugAssertUnconfigured(#function)
                return false
            },
            clearDestinationForCacheReset: {
                ReferenceEntityRuntime.debugAssertUnconfigured(#function)
            },
            removeCalloutHistoryForMarkerID: { _ in
                ReferenceEntityRuntime.debugAssertUnconfigured(#function)
            }
        )
    }

    private static var integration = Integration.unconfigured

    static func configure(with integration: Integration) {
        self.integration = integration
    }

    static func resetForTesting() {
        integration = .unconfigured
    }

    static func updateReferenceInCloud(_ markerParameters: MarkerParameters) {
        integration.updateReferenceInCloud(markerParameters)
    }

    static func removeReferenceFromCloud(markerID: String) {
        integration.removeReferenceFromCloud(markerID)
    }

    static func didAddReferenceEntity(id: String,
                                      type: AddedTelemetryType?,
                                      includesAnnotation: Bool,
                                      context: String?,
                                      notify: Bool) {
        integration.didAddReferenceEntity(id, type, includesAnnotation, context, notify)
    }

    static func didUpdateReferenceEntity(id: String,
                                         includesAnnotation: Bool,
                                         context: String?) {
        integration.didUpdateReferenceEntity(id, includesAnnotation, context)
    }

    static func notifyReferenceEntityUpdated(id: String) {
        integration.notifyReferenceEntityUpdated(id)
    }

    static func notifyReferenceEntityRemoved(id: String) {
        integration.notifyReferenceEntityRemoved(id)
    }

    static func didRemoveReferenceEntity(id: String) {
        integration.didRemoveReferenceEntity(id)
    }

    static func setDestinationTemporaryIfMatchingID(_ id: String) throws -> Bool {
        try integration.setDestinationTemporaryIfMatchingID(id)
    }

    static func clearDestinationForCacheReset() async throws {
        try await integration.clearDestinationForCacheReset()
    }

    static func removeCalloutHistoryForMarkerID(_ markerID: String) {
        integration.removeCalloutHistoryForMarkerID(markerID)
    }

    static func didPersistReferenceEntitySelection(id: String) {
        notifyReferenceEntityUpdated(id: id)
    }

    static func didPersistReferenceEntityTemporaryState(id: String) {
        notifyReferenceEntityUpdated(id: id)
    }

    static func didPersistUpdatedReferenceEntity(id: String,
                                                 includesAnnotation: Bool,
                                                 context: String?,
                                                 markerParameters: MarkerParameters?) {
        if let markerParameters {
            updateReferenceInCloud(markerParameters)
        }

        didUpdateReferenceEntity(id: id,
                                 includesAnnotation: includesAnnotation,
                                 context: context)
    }

    static func didPersistAddedReferenceEntity(id: String,
                                               type: AddedTelemetryType?,
                                               includesAnnotation: Bool,
                                               context: String?,
                                               notify: Bool,
                                               markerParameters: MarkerParameters?) {
        if let markerParameters {
            updateReferenceInCloud(markerParameters)
        }

        guard type != nil || notify else {
            return
        }

        didAddReferenceEntity(id: id,
                              type: type,
                              includesAnnotation: includesAnnotation,
                              context: context,
                              notify: notify)
    }

    static func prepareToRemoveReferenceEntity(id: String,
                                               entityKey: String??) throws -> RemovalPreparationResult {
        if try setDestinationTemporaryIfMatchingID(id) {
            notifyReferenceEntityRemoved(id: id)
            return .retainedAsTemporaryDestination
        }

        if case .some(nil) = entityKey {
            removeCalloutHistoryForMarkerID(id)
        }

        return .readyForDeletion
    }

    static func willDeletePersistedReferenceEntity(id: String) {
        removeReferenceFromCloud(markerID: id)
    }

    static func didDeletePersistedReferenceEntity(id: String) {
        didRemoveReferenceEntity(id: id)
    }

    static func prepareForCacheReset() async throws {
        try await clearDestinationForCacheReset()
    }

    nonisolated private static func debugAssertUnconfigured(_ method: StaticString) {
#if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            assertionFailure("ReferenceEntityRuntime is unconfigured when calling \(method)")
        }
#endif
    }
}

extension Notification.Name {
    static let routeAdded = Notification.Name("GDARouteAdded")
    static let routeUpdated = Notification.Name("GDARouteUpdated")
    static let routeDeleted = Notification.Name("GDARouteDeleted")
}

extension Route {
    @MainActor
    var isActive: Bool {
        RouteRuntime.isRouteActive(id: id)
    }
}
