//
//  GRDBReferenceStorageService.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSData

@MainActor
public struct GRDBReferenceStorageService {
    private let store: GRDBUserDataStore
    private let cacheReadService: GRDBSpatialCacheReadService
    private let cacheService: GRDBSpatialCacheMaintenanceService
    private let resolvePointOfInterestByKey: @MainActor (String) async -> POI?
    private let updateWaypointInAllRoutesForMarkerID: @MainActor (String) async throws -> Void
    private let removeWaypointFromAllRoutesForMarkerID: @MainActor (String) async throws -> Void

    public init(
        store: GRDBUserDataStore,
        mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService(),
        resolvePointOfInterestByKey: (@MainActor (String) async -> POI?)? = nil,
        updateWaypointInAllRoutesForMarkerID: (@MainActor (String) async throws -> Void)? = nil,
        removeWaypointFromAllRoutesForMarkerID: (@MainActor (String) async throws -> Void)? = nil
    ) {
        self.store = store
        self.cacheReadService = GRDBSpatialCacheReadService(cacheService: mirror)
        self.cacheService = mirror
        self.resolvePointOfInterestByKey = resolvePointOfInterestByKey ?? { key in
            await GRDBPointOfInterestStorageService(cacheService: mirror).pointOfInterest(byKey: key)
        }
        self.updateWaypointInAllRoutesForMarkerID = updateWaypointInAllRoutesForMarkerID ?? { markerID in
            try await GRDBRouteStorageService(
                store: store,
                resolvePointOfInterestByKey: resolvePointOfInterestByKey
            )
            .updateWaypointInAllRoutes(markerId: markerID)
        }
        self.removeWaypointFromAllRoutesForMarkerID = removeWaypointFromAllRoutesForMarkerID ?? { markerID in
            try await GRDBRouteStorageService(
                store: store,
                resolvePointOfInterestByKey: resolvePointOfInterestByKey
            )
            .removeWaypointFromAllRoutes(markerId: markerID)
        }
    }

    public func referenceEntities() async -> [ReferenceEntity] {
        do {
            return try store.referenceEntities()
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load reference entities from GRDB: \(error)")
            return []
        }
    }

    public func referenceEntity(byID id: String) async -> ReferenceEntity? {
        do {
            return try store.referenceEntity(byID: id)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load reference entity \(id) from GRDB: \(error)")
            return nil
        }
    }

    public func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? {
        do {
            return try store.referenceEntity(byEntityKey: key)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load reference entity for key \(key) from GRDB: \(error)")
            return nil
        }
    }

    public func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? {
        do {
            return try store.referenceEntity(byCoordinate: coordinate)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load reference entity for coordinate \(coordinate) from GRDB: \(error)")
            return nil
        }
    }

    public func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? {
        do {
            return try store.referenceEntity(byGenericLocation: location)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load reference entity for generic location \(location.key) from GRDB: \(error)")
            return nil
        }
    }

    public func referenceMetadata(byID id: String) async -> ReferenceReadMetadata? {
        do {
            return try store.referenceMetadata(byID: id)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load reference metadata for \(id) from GRDB: \(error)")
            return nil
        }
    }

    public func markerParameters(byID id: String) async -> MarkerParameters? {
        do {
            return try await store.markerParameters(
                byID: id,
                resolvePointOfInterestByKey: resolvePointOfInterestByKey
            )
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load marker parameters \(id) from GRDB: \(error)")
            return nil
        }
    }

    public func markerParameters(for entity: POI) async -> MarkerParameters? {
        do {
            return try await store.markerParameters(
                for: entity,
                resolvePointOfInterestByKey: resolvePointOfInterestByKey
            )
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load marker parameters for POI \(entity.key) from GRDB: \(error)")
            return nil
        }
    }

    public func markerParametersForBackup() async -> [MarkerParameters] {
        do {
            return try await store.markerParametersForBackup(resolvePointOfInterestByKey: resolvePointOfInterestByKey)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load marker backup parameters from GRDB: \(error)")
            return []
        }
    }

    public func cachedAddressRecords() async -> [AddressCacheRecord] {
        cacheReadService.resolvedCachedAddressRecords()
    }

    public func referenceMetadataExists(id: String) async -> Bool {
        do {
            return try store.referenceMetadataExists(id: id)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to test reference metadata existence for \(id) in GRDB: \(error)")
            return false
        }
    }

    public func routeNames(containingMarkerID markerID: String) async -> [String] {
        do {
            return try store.routeNames(containingMarkerID: markerID)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to load route names for marker \(markerID) from GRDB: \(error)")
            return []
        }
    }

    public func addReferenceEntity(
        entityKey: String,
        nickname: String?,
        estimatedAddress: String?,
        annotation: String?
    ) async throws -> String {
        try await addReferenceEntity(
            entityKey: entityKey,
            nickname: nickname,
            estimatedAddress: estimatedAddress,
            annotation: annotation,
            temporary: false,
            notify: true
        )
    }

    public func addReferenceEntity(
        location: GenericLocation,
        nickname: String?,
        estimatedAddress: String?,
        annotation: String?
    ) async throws -> String {
        try await addReferenceEntity(
            location: location,
            nickname: nickname,
            estimatedAddress: estimatedAddress,
            annotation: annotation,
            temporary: false,
            notify: true
        )
    }

    public func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String {
        try await addReferenceEntity(
            entityKey: entityKey,
            nickname: nil,
            estimatedAddress: estimatedAddress,
            annotation: nil,
            temporary: true,
            notify: true
        )
    }

    public func addTemporaryReferenceEntity(
        location: GenericLocation,
        nickname: String?,
        estimatedAddress: String?
    ) async throws -> String {
        try await addReferenceEntity(
            location: location,
            nickname: nickname,
            estimatedAddress: estimatedAddress,
            annotation: nil,
            temporary: true,
            notify: true
        )
    }

    public func updateReferenceEntity(
        id: String,
        location: SSGeoCoordinate?,
        nickname: String?,
        estimatedAddress: String?,
        annotation: String?
    ) async throws {
        guard let existing = try store.referenceEntity(byID: id) else {
            return
        }

        let locationChanged = location.map {
            !$0.clCoordinate.approximatelyEquals(existing.coordinate.clCoordinate)
        } ?? false

        if existing.nickname == nickname,
           existing.estimatedAddress == estimatedAddress,
           existing.annotation == annotation,
           !locationChanged,
           !existing.isTemp {
            return
        }

        let now = Date()
        let updatedCoordinate = location ?? existing.coordinate
        let resolvedNickname: String?
        if locationChanged,
           nickname == nil,
           let entityKey = existing.entityKey,
           let poi = await resolvePointOfInterestByKey(entityKey) {
            resolvedNickname = poi.localizedName
        } else {
            resolvedNickname = nickname
        }

        let updatedAddress: String?
        if let estimatedAddress, !estimatedAddress.isEmpty {
            updatedAddress = estimatedAddress
        } else {
            updatedAddress = existing.estimatedAddress
        }

        let updatedReference = ReferenceEntity(
            id: existing.id,
            entityKey: locationChanged ? nil : existing.entityKey,
            lastUpdatedDate: now,
            lastSelectedDate: now,
            isNew: existing.isTemp,
            isTemp: false,
            coordinate: updatedCoordinate,
            nickname: resolvedNickname,
            estimatedAddress: updatedAddress,
            annotation: annotation?.isEmpty == false ? annotation : nil
        )

        try store.persistReference(updatedReference)

        if !locationChanged, let entityKey = updatedReference.entityKey {
            _ = try cacheService.persistPointOfInterestSelectionDate(now, forKey: entityKey)
        }

        let markerParameters = await store.markerParameters(
            for: updatedReference,
            resolvePointOfInterestByKey: resolvePointOfInterestByKey
        )
        ReferenceEntityRuntime.didPersistUpdatedReferenceEntity(
            id: updatedReference.id,
            includesAnnotation: updatedReference.annotation?.isEmpty == false,
            context: nil,
            markerParameters: markerParameters
        )

        if locationChanged {
            try await updateWaypointInAllRoutesForMarkerID(updatedReference.id)
        }
    }

    public func importReferenceEntityFromCloud(markerParameters: MarkerParameters, entity: POI) async throws {
        guard let id = markerParameters.id else {
            throw ReferenceEntityError.cannotAddMarker
        }

        let reference = ReferenceEntity(
            id: id,
            entityKey: entity is GenericLocation ? nil : entity.key,
            lastUpdatedDate: nil,
            lastSelectedDate: nil,
            isNew: true,
            isTemp: false,
            coordinate: SSGeoCoordinate(
                latitude: markerParameters.location.coordinate.latitude,
                longitude: markerParameters.location.coordinate.longitude
            ),
            nickname: markerParameters.nickname,
            estimatedAddress: markerParameters.estimatedAddress,
            annotation: markerParameters.annotation
        )

        try store.persistReference(reference)
        try await updateWaypointInAllRoutesForMarkerID(reference.id)
    }

    public func markReferenceEntitySelected(id: String) async throws {
        let date = Date()
        guard let reference = try store.markReferenceSelected(id: id, at: date) else {
            return
        }

        if let entityKey = reference.entityKey {
            _ = try cacheService.persistPointOfInterestSelectionDate(date, forKey: entityKey)
        }

        ReferenceEntityRuntime.didPersistReferenceEntitySelection(id: id)
    }

    public func setReferenceEntityTemporary(id: String, temporary: Bool) async throws {
        guard try store.setReferenceTemporary(id: id, temporary: temporary) != nil else {
            return
        }

        ReferenceEntityRuntime.didPersistReferenceEntityTemporaryState(id: id)
    }

    public func removeReferenceEntity(id: String) async throws {
        guard let reference = try store.referenceEntity(byID: id) else {
            return
        }

        let removalPreparation = try await ReferenceEntityRuntime.prepareToRemoveReferenceEntity(
            id: id,
            entityKey: .some(reference.entityKey)
        )
        if removalPreparation == .retainedAsTemporaryDestination {
            return
        }

        try await removeWaypointFromAllRoutesForMarkerID(id)

        ReferenceEntityRuntime.willDeletePersistedReferenceEntity(id: reference.id)
        _ = try store.deleteReference(id: id)
        ReferenceEntityRuntime.didDeletePersistedReferenceEntity(id: id)
    }

    public func removeTemporaryReferenceEntities() async throws {
        try store.removeTemporaryReferenceEntities()
    }

    public func removeAllReferenceEntities() async throws {
        try await ReferenceEntityRuntime.prepareForCacheReset()

        let references = try store.referenceEntities()
        for reference in references {
            ReferenceEntityRuntime.willDeletePersistedReferenceEntity(id: reference.id)
            _ = try store.deleteReference(id: reference.id)
            ReferenceEntityRuntime.didDeletePersistedReferenceEntity(id: reference.id)
        }
    }

    public func restoreCachedAddresses(_ addresses: [AddressCacheRecord]) async throws {
        try cacheService.storeCachedAddresses(addresses)
    }

    public func cleanCorruptReferenceEntities() async throws {
        let candidates = try store.referenceEntities().filter { !$0.isTemp && $0.nickname == nil }

        for candidate in candidates {
            if let entityKey = candidate.entityKey,
               await resolvePointOfInterestByKey(entityKey) != nil {
                continue
            }

            try await removeReferenceEntity(id: candidate.id)
        }
    }

    public func clearNewReferenceEntitiesAndRoutes() async throws {
        try store.clearNewReferences()
        try store.clearNewRoutes()
    }

    func persistedWaypointMarkerID(for waypoint: RouteWaypoint) async throws -> String? {
        if let existing = try store.referenceEntity(byID: waypoint.markerId) {
            try await updateReferenceEntity(
                id: existing.id,
                location: existing.coordinate,
                nickname: existing.nickname,
                estimatedAddress: existing.estimatedAddress,
                annotation: existing.annotation
            )
            return existing.id
        }

        guard let importedReferenceEntity = waypoint.importedReferenceEntity else {
            return nil
        }

        if let entityKey = importedReferenceEntity.entityKey {
            return try await addReferenceEntity(
                entityKey: entityKey,
                nickname: importedReferenceEntity.nickname,
                estimatedAddress: importedReferenceEntity.estimatedAddress,
                annotation: importedReferenceEntity.annotation
            )
        }

        let location = GenericLocation(
            coordinate: importedReferenceEntity.coordinate,
            name: importedReferenceEntity.nickname ?? "",
            address: importedReferenceEntity.estimatedAddress
        )
        return try await addReferenceEntity(
            location: location,
            nickname: importedReferenceEntity.nickname,
            estimatedAddress: importedReferenceEntity.estimatedAddress,
            annotation: importedReferenceEntity.annotation
        )
    }

    private func addReferenceEntity(
        entityKey: String,
        nickname: String?,
        estimatedAddress: String?,
        annotation: String?,
        temporary: Bool,
        notify: Bool
    ) async throws -> String {
        if let existing = try store.referenceEntity(byEntityKey: entityKey) {
            try await updateReferenceEntity(
                id: existing.id,
                location: nil,
                nickname: nickname,
                estimatedAddress: estimatedAddress,
                annotation: annotation
            )
            return existing.id
        }

        guard let entity = await resolvePointOfInterestByKey(entityKey) else {
            throw ReferenceEntityError.entityDoesNotExist
        }

        let reference = ReferenceEntity(
            id: UUID().uuidString,
            entityKey: entityKey,
            lastUpdatedDate: Date(),
            lastSelectedDate: nil,
            isNew: !temporary,
            isTemp: temporary,
            coordinate: entity.centroidCoordinate,
            nickname: nickname,
            estimatedAddress: entity.isAddress ? entity.addressLine : estimatedAddress,
            annotation: annotation
        )

        try store.persistReference(reference)

        let markerParameters = !temporary
            ? await store.markerParameters(
                for: reference,
                resolvedPointOfInterest: entity,
                resolvePointOfInterestByKey: resolvePointOfInterestByKey
            )
            : nil
        let telemetryType: ReferenceEntityRuntime.AddedTelemetryType? = temporary ? nil : (entity.isAddress ? .address : .poi)
        ReferenceEntityRuntime.didPersistAddedReferenceEntity(
            id: reference.id,
            type: telemetryType,
            includesAnnotation: annotation?.isEmpty == false,
            context: nil,
            notify: notify,
            markerParameters: markerParameters
        )

        return reference.id
    }

    private func addReferenceEntity(
        location: GenericLocation,
        nickname: String?,
        estimatedAddress: String?,
        annotation: String?,
        temporary: Bool,
        notify: Bool
    ) async throws -> String {
        if let existing = try store.referenceEntity(byGenericLocation: location) {
            let tempStatusMatches = existing.isTemp == temporary
            let propertiesMatch = existing.nickname == nickname
                && existing.estimatedAddress == estimatedAddress
                && existing.annotation == annotation
            let shouldDowngradeMarker = !existing.isTemp && temporary && propertiesMatch

            if tempStatusMatches || shouldDowngradeMarker {
                try await updateReferenceEntity(
                    id: existing.id,
                    location: nil,
                    nickname: nickname,
                    estimatedAddress: estimatedAddress,
                    annotation: annotation
                )
            }

            return existing.id
        }

        let reference = ReferenceEntity(
            id: UUID().uuidString,
            entityKey: nil,
            lastUpdatedDate: Date(),
            lastSelectedDate: nil,
            isNew: !temporary,
            isTemp: temporary,
            coordinate: location.geoCoordinate,
            nickname: nickname,
            estimatedAddress: estimatedAddress,
            annotation: annotation
        )

        try store.persistReference(reference)

        let markerParameters = !temporary
            ? await store.markerParameters(
                for: reference,
                resolvePointOfInterestByKey: resolvePointOfInterestByKey
            )
            : nil
        let telemetryType: ReferenceEntityRuntime.AddedTelemetryType? = temporary ? nil : .genericLocation
        ReferenceEntityRuntime.didPersistAddedReferenceEntity(
            id: reference.id,
            type: telemetryType,
            includesAnnotation: annotation?.isEmpty == false,
            context: nil,
            notify: notify,
            markerParameters: markerParameters
        )

        return reference.id
    }
}
