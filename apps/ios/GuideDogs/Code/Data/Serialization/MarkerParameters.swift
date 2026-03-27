//
//  MarkerParameters.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation
import SSDataContracts
import SoundscapeIOSData
import struct SSDataDomain.ReferenceEntity

enum ImportMarkerError: Error {
    case invalidParameter
    case entityNotFound
    case unableToImportLocalEntity
    case failedToFetchMarker
}

extension SSDataContracts.MarkerParameters {
    @MainActor
    init?(marker: ReferenceEntity) {
        self.init(entity: marker.getPOI(),
                  markerId: marker.id,
                  estimatedAddress: marker.estimatedAddress,
                  nickname: marker.nickname,
                  annotation: marker.annotation,
                  lastUpdatedDate: marker.lastUpdatedDate)
    }

    @MainActor
    init?(markerId: String) async {
        guard let marker = await StorageServiceRegistry.references.markerParameters(byID: markerId) else {
            return nil
        }

        self = marker
    }

    @MainActor
    init?(entity: POI) async {
        guard let marker = await StorageServiceRegistry.references.markerParameters(for: entity) else {
            self.init(entity: entity,
                      markerId: nil,
                      estimatedAddress: nil,
                      nickname: nil,
                      annotation: nil,
                      lastUpdatedDate: nil)
            return
        }

        self = marker
    }

    @MainActor
    init?(entity: POI, using spatialRead: any SoundscapeIOSData.SpatialReadContract) async {
        let matchedMarker: ReferenceEntity?
        if let location = entity as? GenericLocation {
            matchedMarker = await spatialRead.referenceEntity(byGenericLocation: location)
        } else {
            matchedMarker = await spatialRead.referenceEntity(byEntityKey: entity.key)
        }

        if let matchedMarker {
            let markerID = matchedMarker.isTemp ? nil : matchedMarker.id
            self.init(entity: entity,
                      markerId: markerID,
                      estimatedAddress: matchedMarker.estimatedAddress,
                      nickname: matchedMarker.nickname,
                      annotation: matchedMarker.annotation,
                      lastUpdatedDate: matchedMarker.lastUpdatedDate)
            return
        }

        self.init(entity: entity,
                  markerId: nil,
                  estimatedAddress: nil,
                  nickname: nil,
                  annotation: nil,
                  lastUpdatedDate: nil)
    }
}
