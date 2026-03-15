//
//  SpatialDataRuntimeEntrypoints.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import CoreLocation
import SSDataContracts
import SSDataDomain
import SoundscapeIOSData
import SoundscapeIOSRealm

typealias SpatialSearchBootstrap = SoundscapeIOSRealm.SpatialSearchBootstrap
typealias ReverseGeocoderLookup = SoundscapeIOSRealm.ReverseGeocoderLookup
typealias RoadAdjacentDataStoreAdapter = SoundscapeIOSRealm.RoadAdjacentDataStoreAdapter
typealias SpatialDataTileEntityStore = SoundscapeIOSRealm.SpatialDataTileEntityStore
typealias SpatialDataTileStore = SoundscapeIOSRealm.SpatialDataTileStore
typealias SpatialDataTileFetchStatus = SoundscapeIOSRealm.SpatialDataTileFetchStatus

@MainActor
enum SpatialPreviewSamples { }

@MainActor
enum SpatialPreviewEnvironment { }

@MainActor
extension Road {
    func intersection(atCoordinate coordinate: CLLocationCoordinate2D) -> Intersection? {
        intersections.first(where: { $0.coordinate == coordinate })
    }
}

@MainActor
struct SpatialDataDestinationEntityStore: DestinationEntityStore {
    private func destinationData(for id: String) -> SpatialDataCacheRuntime.ReferenceEntityData? {
        SpatialDataCacheRuntime.referenceEntity(byID: id)
    }

    func destinationPOI(forReferenceID id: String) -> POI? {
        destinationData(for: id)?.poi
    }

    func destinationEntityKey(forReferenceID id: String) -> String? {
        destinationData(for: id)?.entityKey
    }

    func destinationIsTemporary(forReferenceID id: String) -> Bool {
        destinationData(for: id)?.isTemporary ?? false
    }

    func destinationNickname(forReferenceID id: String) -> String? {
        destinationData(for: id)?.nickname
    }

    func destinationEstimatedAddress(forReferenceID id: String) -> String? {
        destinationData(for: id)?.estimatedAddress
    }

    func markReferenceEntitySelected(forReferenceID id: String) async throws {
        try await DataContractRegistry.spatialData.markReferenceEntitySelected(id: id)
    }

    func setReferenceEntityTemporary(forReferenceID id: String, temporary: Bool) async throws {
        try await DataContractRegistry.spatialData.setReferenceEntityTemporary(id: id, temporary: temporary)
    }

    func referenceEntityID(forGenericLocation location: GenericLocation) async -> String? {
        await DataContractRegistry.spatialData.referenceEntity(byGenericLocation: location)?.id
    }

    func referenceEntityID(forEntityKey key: String) async -> String? {
        await DataContractRegistry.spatialData.referenceEntity(byEntityKey: key)?.id
    }

    func addTemporaryReferenceEntity(location: GenericLocation, estimatedAddress: String?) async throws -> String {
        try await DataContractRegistry.spatialData.addTemporaryReferenceEntity(location: location,
                                                                               nickname: nil,
                                                                               estimatedAddress: estimatedAddress)
    }

    func addTemporaryReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?) async throws -> String {
        try await DataContractRegistry.spatialData.addTemporaryReferenceEntity(location: location,
                                                                               nickname: nickname,
                                                                               estimatedAddress: estimatedAddress)
    }

    func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String {
        try await DataContractRegistry.spatialData.addTemporaryReferenceEntity(entityKey: entityKey,
                                                                               estimatedAddress: estimatedAddress)
    }

    func removeAllTemporaryReferenceEntities() async throws {
        try await DataContractRegistry.spatialData.removeTemporaryReferenceEntities()
    }
}
