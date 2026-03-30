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
import SSDataDomain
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
        self.init(entity: marker.getPOI(using: AppContext.shared.dataServices),
                  markerId: marker.id,
                  estimatedAddress: marker.estimatedAddress,
                  nickname: marker.nickname,
                  annotation: marker.annotation,
                  lastUpdatedDate: marker.lastUpdatedDate)
    }

    @MainActor
    init?(markerId: String) async {
        guard let marker = await AppContext.shared.dataServices.references.markerParameters(byID: markerId) else {
            return nil
        }

        self = marker
    }

    @MainActor
    init?(entity: POI) async {
        guard let marker = await AppContext.shared.dataServices.references.markerParameters(for: entity) else {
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
}
