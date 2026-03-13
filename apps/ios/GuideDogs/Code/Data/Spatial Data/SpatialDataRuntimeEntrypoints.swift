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

@MainActor
enum SpatialSearchBootstrap { }

@MainActor
enum ReverseGeocoderLookup { }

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

extension SpatialSearchBootstrap {
    static func configureDefaults() {
        SpatialDataCacheRuntime.configureDefaults()
    }
}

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
enum RoadAdjacentDataStoreAdapter {
    static func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity] {
        SpatialDataCacheRuntime.referenceEntities(near: coordinate, range: range)
    }
}

@MainActor
struct SpatialDataDestinationEntityStore: DestinationEntityStore {
    private func referenceEntityData(forReferenceID id: String) -> SpatialDataCacheRuntime.ReferenceEntityData? {
        SpatialDataCacheRuntime.referenceEntity(byID: id)
    }

    func destinationPOI(forReferenceID id: String) -> POI? {
        referenceEntityData(forReferenceID: id)?.poi
    }

    func destinationEntityKey(forReferenceID id: String) -> String? {
        referenceEntityData(forReferenceID: id)?.entityKey
    }

    func destinationIsTemporary(forReferenceID id: String) -> Bool {
        referenceEntityData(forReferenceID: id)?.isTemporary ?? false
    }

    func destinationNickname(forReferenceID id: String) -> String? {
        referenceEntityData(forReferenceID: id)?.nickname
    }

    func destinationEstimatedAddress(forReferenceID id: String) -> String? {
        referenceEntityData(forReferenceID: id)?.estimatedAddress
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
