// Copyright (c) Soundscape Community Contributers.

import SSDataContracts
import SSDataDomain

public extension GRDBUserDataStore {
    @MainActor
    func referenceMetadataExists(id: String) throws -> Bool {
        try referenceMetadata(byID: id) != nil
    }

    @MainActor
    func markerParameters(
        byID id: String,
        resolvePointOfInterestByKey: (String) async -> POI?
    ) async throws -> MarkerParameters? {
        guard let reference = try referenceEntity(byID: id) else {
            return nil
        }

        return await markerParameters(
            for: reference,
            resolvePointOfInterestByKey: resolvePointOfInterestByKey
        )
    }

    @MainActor
    func markerParameters(
        for entity: POI,
        resolvePointOfInterestByKey: (String) async -> POI?
    ) async throws -> MarkerParameters? {
        let reference: ReferenceEntity?
        if let location = entity as? GenericLocation {
            reference = try referenceEntity(byCoordinate: location.geoCoordinate)
        } else {
            reference = try referenceEntity(byEntityKey: entity.key)
        }

        guard let reference else {
            return nil
        }

        return await markerParameters(
            for: reference,
            resolvePointOfInterestByKey: resolvePointOfInterestByKey
        )
    }

    @MainActor
    func markerParameters(
        for reference: ReferenceEntity,
        resolvedPointOfInterest: POI? = nil,
        resolvePointOfInterestByKey: (String) async -> POI?
    ) async -> MarkerParameters? {
        let pointOfInterest: POI
        if let resolvedPointOfInterest {
            pointOfInterest = resolvedPointOfInterest
        } else if let entityKey = reference.entityKey,
                  let resolvedPointOfInterest = await resolvePointOfInterestByKey(entityKey) {
            pointOfInterest = resolvedPointOfInterest
        } else {
            pointOfInterest = GenericLocation(ref: reference)
        }

        return MarkerParameters(
            entity: pointOfInterest,
            markerId: reference.id,
            estimatedAddress: reference.estimatedAddress,
            nickname: reference.nickname,
            annotation: reference.annotation,
            lastUpdatedDate: reference.lastUpdatedDate
        )
    }

    @MainActor
    func markerParametersForBackup(
        resolvePointOfInterestByKey: (String) async -> POI?
    ) async throws -> [MarkerParameters] {
        let references = try referenceEntities()
        var parameters: [MarkerParameters] = []
        parameters.reserveCapacity(references.count)

        for reference in references {
            if let markerParameters = await markerParameters(
                    for: reference,
                    resolvePointOfInterestByKey: resolvePointOfInterestByKey
                ) {
                parameters.append(markerParameters)
            }
        }

        return parameters
    }
}
