//
//  SpatialDataRuntimeEntrypoints.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import CoreLocation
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
enum RoadAdjacentDataStoreAdapter {
    static func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity] {
        SpatialDataCache.referenceEntitiesNear(coordinate, range: range).map(\.domainEntity)
    }
}

@MainActor
struct SpatialDataDestinationEntityStore: DestinationEntityStore {
    private func snapshot(forReferenceID id: String) -> ReferenceEntitySnapshot? {
        ReferenceEntityLookup.snapshot(byID: id)
    }

    func destinationPOI(forReferenceID id: String) -> POI? {
        snapshot(forReferenceID: id)?.poi
    }

    func destinationEntityKey(forReferenceID id: String) -> String? {
        snapshot(forReferenceID: id)?.entityKey
    }

    func destinationIsTemporary(forReferenceID id: String) -> Bool {
        snapshot(forReferenceID: id)?.isTemporary ?? false
    }

    func destinationNickname(forReferenceID id: String) -> String? {
        snapshot(forReferenceID: id)?.nickname
    }

    func destinationEstimatedAddress(forReferenceID id: String) -> String? {
        snapshot(forReferenceID: id)?.estimatedAddress
    }

    func markReferenceEntitySelected(forReferenceID id: String) async throws {
        try await DataContractRegistry.spatialWrite.markReferenceEntitySelected(id: id)
    }

    func setReferenceEntityTemporary(forReferenceID id: String, temporary: Bool) throws {
        try ReferenceEntityLookup.setTemporary(id: id, temporary: temporary)
    }

    func referenceEntityID(forGenericLocation location: GenericLocation) async -> String? {
        await DataContractRegistry.spatialRead.referenceEntity(byGenericLocation: location)?.id
    }

    func referenceEntityID(forEntityKey key: String) async -> String? {
        await DataContractRegistry.spatialRead.referenceEntity(byEntityKey: key)?.id
    }

    func addTemporaryReferenceEntity(location: GenericLocation, estimatedAddress: String?) async throws -> String {
        try await RealmReferenceEntity.add(location: location,
                                           nickname: nil,
                                           estimatedAddress: estimatedAddress,
                                           annotation: nil,
                                           temporary: true,
                                           context: nil,
                                           using: DataContractRegistry.spatialRead)
    }

    func addTemporaryReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?) async throws -> String {
        try await RealmReferenceEntity.add(location: location,
                                           nickname: nickname,
                                           estimatedAddress: estimatedAddress,
                                           annotation: nil,
                                           temporary: true,
                                           context: nil,
                                           using: DataContractRegistry.spatialRead)
    }

    func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String {
        try await RealmReferenceEntity.add(entityKey: entityKey,
                                           nickname: nil,
                                           estimatedAddress: estimatedAddress,
                                           annotation: nil,
                                           temporary: true,
                                           context: nil,
                                           using: DataContractRegistry.spatialRead)
    }

    func removeAllTemporaryReferenceEntities() async throws {
        try await DataContractRegistry.spatialMaintenanceWrite.removeTemporaryReferenceEntities()
    }
}

@MainActor
enum LocationDetailStoreAdapter {
    static func poi(byKey key: String) -> POI? {
        SpatialDataCache.searchByKey(key: key)
    }

    static func markPOISelected(_ entity: SelectablePOI) throws {
        var selectablePOI = entity

        try autoreleasepool {
            let cache = try RealmHelper.getCacheRealm()
            try cache.write {
                selectablePOI.lastSelectedDate = Date()
            }
        }
    }
}
