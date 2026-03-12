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
extension Road {
    var intersections: [Intersection] {
        SpatialDataCache.intersections(forRoadKey: key) ?? []
    }

    func intersection(atCoordinate coordinate: CLLocationCoordinate2D) -> Intersection? {
        SpatialDataCache.intersection(forRoadKey: key, atCoordinate: coordinate)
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
    func destinationPOI(forReferenceID id: String) -> POI? {
        RealmReferenceEntity.entity(byID: id)?.getPOI()
    }

    func destinationEntityKey(forReferenceID id: String) -> String? {
        RealmReferenceEntity.entity(byID: id)?.entityKey
    }

    func destinationIsTemporary(forReferenceID id: String) -> Bool {
        RealmReferenceEntity.entity(byID: id)?.isTemp ?? false
    }

    func destinationNickname(forReferenceID id: String) -> String? {
        RealmReferenceEntity.entity(byID: id)?.nickname
    }

    func destinationEstimatedAddress(forReferenceID id: String) -> String? {
        RealmReferenceEntity.entity(byID: id)?.estimatedAddress
    }

    func markReferenceEntitySelected(forReferenceID id: String) throws {
        try RealmReferenceEntity.markSelected(id: id)
    }

    func setReferenceEntityTemporary(forReferenceID id: String, temporary: Bool) throws {
        try RealmReferenceEntity.setTemporary(id: id, temporary: temporary)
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
        try RealmReferenceEntity.removeAllTemporary()
    }
}

@MainActor
enum LocationDetailStoreAdapter {
    static func poi(byKey key: String) -> POI? {
        SpatialDataCache.searchByKey(key: key)
    }

    static func referenceEntity(byID id: String) -> ReferenceEntity? {
        RealmReferenceEntity.entity(byID: id)?.domainEntity
    }

    static func referenceEntity(byEntityKey key: String) -> ReferenceEntity? {
        SpatialDataCache.referenceEntityByEntityKey(key)?.domainEntity
    }

    static func referenceEntity(byLocation coordinate: CLLocationCoordinate2D) -> ReferenceEntity? {
        SpatialDataCache.referenceEntityByLocation(coordinate)?.domainEntity
    }

    static func markReferenceEntitySelected(forReferenceID id: String) throws {
        try RealmReferenceEntity.markSelected(id: id)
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
