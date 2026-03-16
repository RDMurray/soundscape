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

typealias IntersectionFactory = SoundscapeIOSRealm.IntersectionFactory
typealias SpatialDataTileEntityStore = SoundscapeIOSRealm.SpatialDataTileEntityStore
typealias SpatialDataTileStore = SoundscapeIOSRealm.SpatialDataTileStore
typealias SpatialDataTileFetchStatus = SoundscapeIOSRealm.SpatialDataTileFetchStatus

@MainActor
enum SpatialSearchBootstrap { }

@MainActor
extension SpatialSearchBootstrap {
    static func configureDefaults() {
        SpatialDataCacheRuntime.configureDefaults()
    }
}

@MainActor
enum ReverseGeocoderLookup { }

@MainActor
extension ReverseGeocoderLookup {
    static func road(by key: String?) -> Road? {
        SpatialDataCacheRuntime.poi(by: key) as? Road
    }

    static func poi(by key: String?) -> POI? {
        SpatialDataCacheRuntime.poi(by: key)
    }

    static func intersection(by key: String?) -> Intersection? {
        SpatialDataCacheRuntime.intersection(by: key)
    }

    static func fetchEstimatedAddress(for location: CLLocation, completion: @escaping (EstimatedAddressReadData?) -> Void) {
        SpatialDataCacheRuntime.fetchEstimatedAddress(for: location, completion: completion)
    }
}

@MainActor
enum RoadAdjacentDataStoreAdapter { }

@MainActor
extension RoadAdjacentDataStoreAdapter {
    static func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity] {
        SpatialDataCacheRuntime.markersNear(coordinate, range: range)
    }
}

@MainActor
enum DestinationReferenceLookup { }

@MainActor
extension DestinationReferenceLookup {
    static func poi(byID id: String) -> POI? {
        SpatialDataCacheRuntime.referenceEntityPOI(byID: id)
    }

    static func entityKey(byID id: String) -> String? {
        SpatialDataCacheRuntime.referenceEntityKey(byID: id)
    }

    static func isTemporary(byID id: String) -> Bool {
        SpatialDataCacheRuntime.referenceEntityIsTemporary(byID: id)
    }

    static func nickname(byID id: String) -> String? {
        SpatialDataCacheRuntime.referenceEntityNickname(byID: id)
    }

    static func estimatedAddress(byID id: String) -> String? {
        SpatialDataCacheRuntime.referenceEntityEstimatedAddress(byID: id)
    }
}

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
    func destinationPOI(forReferenceID id: String) -> POI? {
        DestinationReferenceLookup.poi(byID: id)
    }

    func destinationEntityKey(forReferenceID id: String) -> String? {
        DestinationReferenceLookup.entityKey(byID: id)
    }

    func destinationIsTemporary(forReferenceID id: String) -> Bool {
        DestinationReferenceLookup.isTemporary(byID: id)
    }

    func destinationNickname(forReferenceID id: String) -> String? {
        DestinationReferenceLookup.nickname(byID: id)
    }

    func destinationEstimatedAddress(forReferenceID id: String) -> String? {
        DestinationReferenceLookup.estimatedAddress(byID: id)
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
