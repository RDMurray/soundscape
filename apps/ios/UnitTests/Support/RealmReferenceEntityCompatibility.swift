//
//  RealmReferenceEntityCompatibility.swift
//  UnitTests
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import CoreLocation
import RealmSwift
import SSDataContracts
import SSDataDomain
@testable import SoundscapeIOSRealm
@testable import Soundscape

@MainActor
extension RealmReferenceEntity {
    func updateLastSelectedDate(to date: Date = Date()) throws {
        let database = try RealmHelper.getDatabaseRealm()

        try database.write {
            self.lastSelectedDate = date
        }

        if let entityKey {
            _ = try GRDBSpatialCacheMaintenanceService().persistPointOfInterestSelectionDate(
                date,
                forKey: entityKey
            )
        }

        ReferenceEntityRuntime.didPersistReferenceEntitySelection(id: id)
        Self.syncCompatibilityReferences(referenceIDs: [id])
    }

    func setTemporary(_ flag: Bool) throws {
        let database = try RealmHelper.getDatabaseRealm()

        let newFlag = self.isTemp && !flag
        try database.write {
            self.isTemp = flag
            self.isNew = newFlag
        }

        ReferenceEntityRuntime.didPersistReferenceEntityTemporaryState(id: id)
        Self.syncCompatibilityReferences(referenceIDs: [id])
    }

    private static func compatibilityUserDataStore() -> GRDBUserDataStore? {
        do {
            return try RealmGRDBUserDataStore.openDefaultStore()
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to open GRDB user-data store for transitional reference sync: \(error)")
            return nil
        }
    }

    private static func syncCompatibilityReferences(referenceIDs: [String] = [], deletedReferenceIDs: [String] = []) {
        guard let store = compatibilityUserDataStore() else {
            return
        }

        for referenceID in Set(referenceIDs) {
            guard let reference = entity(byID: referenceID)?.domainEntity else {
                continue
            }

            do {
                try store.persistReference(reference)
            } catch {
                RealmBackendSupportRuntime.logAppError("Unable to mirror reference entity \(referenceID) into GRDB: \(error)")
            }
        }

        for referenceID in Set(deletedReferenceIDs) {
            do {
                _ = try store.deleteReference(id: referenceID)
            } catch {
                RealmBackendSupportRuntime.logAppError("Unable to remove deleted reference entity \(referenceID) from GRDB: \(error)")
            }
        }
    }

    static func entity(byID id: String) -> RealmReferenceEntity? {
        guard let database = try? RealmHelper.getDatabaseRealm() else {
            return nil
        }

        return database.object(ofType: RealmReferenceEntity.self, forPrimaryKey: id)
    }

    static func markSelected(id: String) throws {
        guard let entity = entity(byID: id) else {
            return
        }

        try entity.updateLastSelectedDate()
    }

    static func addTemporary(entityKey: String, estimatedAddress: String?) throws -> String {
        try addSynchronously(
            entityKey: entityKey,
            nickname: nil,
            estimatedAddress: estimatedAddress,
            annotation: nil,
            temporary: true,
            context: nil,
            notify: true
        )
    }

    static func addTemporary(location: GenericLocation, estimatedAddress: String?) throws -> String {
        try addSynchronously(
            location: location,
            nickname: nil,
            estimatedAddress: estimatedAddress,
            annotation: nil,
            temporary: true,
            context: nil,
            notify: true
        )
    }

    static func addTemporary(location: GenericLocation, nickname: String?, estimatedAddress: String?) throws -> String {
        try addSynchronously(
            location: location,
            nickname: nickname,
            estimatedAddress: estimatedAddress,
            annotation: nil,
            temporary: true,
            context: nil,
            notify: true
        )
    }

    private static func addSynchronously(
        entityKey: String,
        nickname: String? = nil,
        estimatedAddress: String? = nil,
        annotation: String? = nil,
        temporary: Bool = false,
        context: String? = nil,
        notify: Bool = true
    ) throws -> String {
        if let existingMarker = compatibilityUserDataStore()
            .flatMap({ try? $0.referenceEntity(byEntityKey: entityKey) })
            .flatMap({ entity(byID: $0.id) }) {
            try update(
                entity: existingMarker,
                nickname: nickname,
                address: estimatedAddress,
                annotation: annotation,
                context: context,
                isTemp: temporary
            )

            return existingMarker.id
        }

        return try addNewReferenceEntityForEntityKey(
            entityKey,
            nickname: nickname,
            estimatedAddress: estimatedAddress,
            annotation: annotation,
            temporary: temporary,
            context: context,
            notify: notify
        )
    }

    static func update(
        entity: RealmReferenceEntity,
        location: CLLocationCoordinate2D? = nil,
        nickname: String?,
        address: String?,
        annotation: String?,
        context: String? = nil,
        isTemp: Bool,
        updateRoutesSynchronously: Bool = true,
        preservePOINameOnLocationChange: Bool = true,
        updateDate: Date = Date(),
        updatePOILastSelectedViaStore: Bool = true,
        updateCloudSynchronously: Bool = true,
        dispatchRuntimeUpdateSynchronously: Bool = true
    ) throws {
        var locChanged = false
        if let loc = location {
            let threshold = CLLocationDegrees(0.0000009)
            let entityCoordinate = entity.coordinate
            locChanged = abs(loc.latitude - entityCoordinate.latitude) > threshold
                || abs(loc.longitude - entityCoordinate.longitude) > threshold
        }

        if entity.nickname == nickname,
           entity.estimatedAddress == address,
           entity.annotation == annotation,
           entity.isTemp == isTemp,
           !locChanged {
            return
        }

        let now = updateDate

        var updatedNickname = nickname
        if locChanged, nickname == nil, preservePOINameOnLocationChange {
            updatedNickname = entity.getPOI().localizedName
        }

        try autoreleasepool {
            let database = try RealmHelper.getDatabaseRealm()
            let previousIsTemp = entity.isTemp

            try database.write {
                if locChanged, let loc = location {
                    entity.entityKey = nil
                    entity.latitude = loc.latitude
                    entity.longitude = loc.longitude
                }

                entity.nickname = updatedNickname

                if let addressLine = address, !addressLine.isEmpty {
                    entity.estimatedAddress = addressLine
                }

                if let annotation, !annotation.isEmpty {
                    entity.annotation = annotation
                } else {
                    entity.annotation = nil
                }

                entity.isTemp = isTemp
                entity.isNew = isTemp ? false : previousIsTemp
                entity.lastUpdatedDate = now
            }

            if updatePOILastSelectedViaStore {
                try entity.updateLastSelectedDate(to: now)
            } else {
                try database.write {
                    entity.lastSelectedDate = now
                }
            }

            let markerParameters = updateCloudSynchronously
                ? markerParametersForCloudStore(marker: entity, entity: entity.getPOI())
                : nil

            if dispatchRuntimeUpdateSynchronously {
                ReferenceEntityRuntime.didPersistUpdatedReferenceEntity(
                    id: entity.id,
                    includesAnnotation: entity.annotation?.isEmpty == false,
                    context: context,
                    markerParameters: markerParameters
                )
            }

            syncCompatibilityReferences(referenceIDs: [entity.id])

            if locChanged, updateRoutesSynchronously {
                try Route.updateWaypointInAllRoutes(markerId: entity.id)
            }
        }
    }

    private static func addSynchronously(
        location: GenericLocation,
        nickname: String? = nil,
        estimatedAddress: String? = nil,
        annotation: String? = nil,
        temporary: Bool = false,
        context: String? = nil,
        notify: Bool = true
    ) throws -> String {
        let existingMarker = compatibilityUserDataStore()
            .flatMap { try? $0.referenceEntity(byGenericLocation: location) }
            .flatMap { entity(byID: $0.id) }

        if let existingMarker {
            let tempStatusMatches = existingMarker.isTemp == temporary
            let propertiesMatch = existingMarker.nickname == nickname &&
                existingMarker.estimatedAddress == estimatedAddress &&
                existingMarker.annotation == annotation
            let shouldDowngradeMarker = !existingMarker.isTemp && temporary && propertiesMatch

            if tempStatusMatches || shouldDowngradeMarker {
                try update(
                    entity: existingMarker,
                    nickname: nickname,
                    address: estimatedAddress,
                    annotation: annotation,
                    context: context,
                    isTemp: temporary
                )
            }

            return existingMarker.id
        }

        return try addNewReferenceEntityForLocation(
            location,
            nickname: nickname,
            estimatedAddress: estimatedAddress,
            annotation: annotation,
            temporary: temporary,
            context: context,
            notify: notify
        )
    }

    private static func addNewReferenceEntityForEntityKey(
        _ entityKey: String,
        nickname: String?,
        estimatedAddress: String?,
        annotation: String?,
        temporary: Bool,
        context: String?,
        notify: Bool
    ) throws -> String {
        try autoreleasepool {
            guard let entity = GRDBSpatialCacheReadService().resolvedPointOfInterest(byKey: entityKey) else {
                throw ReferenceEntityError.entityDoesNotExist
            }

            return try addNewReferenceEntity(
                for: entity,
                entityKey: entityKey,
                nickname: nickname,
                estimatedAddress: estimatedAddress,
                annotation: annotation,
                temporary: temporary,
                context: context,
                notify: notify
            )
        }
    }

    private static func addNewReferenceEntity(
        for entity: POI,
        entityKey: String,
        nickname: String?,
        estimatedAddress: String?,
        annotation: String?,
        temporary: Bool,
        context: String?,
        notify: Bool,
        updateCloudSynchronously: Bool = true,
        dispatchRuntimeSynchronously: Bool = true
    ) throws -> String {
        let database = try RealmHelper.getDatabaseRealm()

        var address = estimatedAddress
        if let addrEntity = entity as? Address {
            address = addrEntity.addressLine
        }

        let reference = RealmReferenceEntity(
            coordinate: entity.centroidCoordinate,
            entityKey: entityKey,
            name: nickname,
            estimatedAddress: address,
            annotation: annotation,
            temp: temporary
        )
        reference.lastUpdatedDate = Date()

        if let lastSelectedDate = reference.lastSelectedDate {
            _ = try GRDBSpatialCacheMaintenanceService().persistPointOfInterestSelectionDate(
                lastSelectedDate,
                forKey: entityKey
            )
        }

        try database.write {
            database.add(reference, update: .modified)
        }

        syncCompatibilityReferences(referenceIDs: [reference.id])

        if dispatchRuntimeSynchronously {
            let markerParameters = !temporary && updateCloudSynchronously
                ? markerParametersForCloudStore(marker: reference, entity: entity)
                : nil
            let telemetryType: ReferenceEntityRuntime.AddedTelemetryType? = temporary
                ? nil
                : (entity is Address ? .address : .poi)
            ReferenceEntityRuntime.didPersistAddedReferenceEntity(
                id: reference.id,
                type: telemetryType,
                includesAnnotation: reference.annotation?.isEmpty == false,
                context: context,
                notify: notify,
                markerParameters: markerParameters
            )
        }

        return reference.id
    }

    private static func markerParametersForCloudStore(marker: RealmReferenceEntity, entity: POI) -> MarkerParameters? {
        MarkerParameters(
            entity: entity,
            markerId: marker.id,
            estimatedAddress: marker.estimatedAddress,
            nickname: marker.nickname,
            annotation: marker.annotation,
            lastUpdatedDate: marker.lastUpdatedDate
        )
    }

    private static func addNewReferenceEntityForLocation(
        _ location: GenericLocation,
        nickname: String?,
        estimatedAddress: String?,
        annotation: String?,
        temporary: Bool,
        context: String?,
        notify: Bool
    ) throws -> String {
        try autoreleasepool {
            let database = try RealmHelper.getDatabaseRealm()

            let name: String?
            if let nickname, !nickname.isEmpty {
                name = nickname
            } else {
                name = location.name
            }

            let address: String?
            if let addressLine = location.addressLine, !addressLine.isEmpty {
                address = addressLine
            } else {
                address = estimatedAddress
            }

            let reference = RealmReferenceEntity(
                location: location,
                name: name,
                estimatedAddress: address,
                annotation: annotation,
                temp: temporary
            )
            reference.lastUpdatedDate = Date()

            try database.write {
                database.add(reference, update: .modified)
            }

            syncCompatibilityReferences(referenceIDs: [reference.id])

            let markerParameters = !temporary
                ? markerParametersForCloudStore(marker: reference, entity: location)
                : nil
            let telemetryType: ReferenceEntityRuntime.AddedTelemetryType? = temporary ? nil : .genericLocation
            ReferenceEntityRuntime.didPersistAddedReferenceEntity(
                id: reference.id,
                type: telemetryType,
                includesAnnotation: reference.annotation?.isEmpty == false,
                context: context,
                notify: notify,
                markerParameters: markerParameters
            )

            return reference.id
        }
    }

    static func removeAllForCacheReset() async throws {
        try await ReferenceEntityRuntime.prepareForCacheReset()

        let database = try RealmHelper.getDatabaseRealm()
        let ids = database.objects(RealmReferenceEntity.self).map(\.id)

        for id in ids {
            guard let entity = database.object(ofType: RealmReferenceEntity.self, forPrimaryKey: id) else {
                continue
            }

            ReferenceEntityRuntime.willDeletePersistedReferenceEntity(id: entity.id)

            try database.write {
                database.delete(entity)
            }

            ReferenceEntityRuntime.didDeletePersistedReferenceEntity(id: id)
        }

        syncCompatibilityReferences(deletedReferenceIDs: Array(ids))
    }

    static func removeAllTemporary() throws {
        let database = try RealmHelper.getDatabaseRealm()
        let temporaryEntities = database.objects(RealmReferenceEntity.self).filter("isTemp == true")

        guard !temporaryEntities.isEmpty else {
            return
        }

        try database.write {
            database.delete(temporaryEntities)
        }

        syncCompatibilityReferences(deletedReferenceIDs: Array(temporaryEntities.map(\.id)))
    }

    static func setTemporary(id: String, temporary: Bool) throws {
        let database = try RealmHelper.getDatabaseRealm()

        guard let entity = database.object(ofType: RealmReferenceEntity.self, forPrimaryKey: id) else {
            return
        }

        try entity.setTemporary(temporary)
    }

    static func clearNew() throws {
        let database = try RealmHelper.getDatabaseRealm()
        let newEntities = database.objects(RealmReferenceEntity.self).filter("isNew == true")

        guard !newEntities.isEmpty else {
            return
        }

        try database.write {
            for entity in newEntities {
                entity.isNew = false
            }
        }

        syncCompatibilityReferences(referenceIDs: Array(newEntities.map(\.id)))
    }
}
