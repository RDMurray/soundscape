//
//  DataContractRegistry.swift
//  UnitTests
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import SSDataContracts
import SSGeo
import SoundscapeIOSData
import struct SSDataDomain.ReferenceEntity
@testable import SoundscapeIOSRealm
@testable import Soundscape

@MainActor
private struct DataContractDefaults {
    let spatialRead: any SoundscapeIOSData.SpatialReadContract
    let spatialWriteFactory: (any SoundscapeIOSData.SpatialReadContract) -> any SoundscapeIOSData.SpatialWriteContract
    let spatialMaintenanceWriteFactory: (any SoundscapeIOSData.SpatialReadContract) -> any SoundscapeIOSData.SpatialMaintenanceWriteContract
}

@MainActor
struct CompositeSpatialDataContract: SoundscapeIOSData.SpatialDataContract {
    private let spatialRead: any SoundscapeIOSData.SpatialReadContract
    private let spatialWrite: any SoundscapeIOSData.SpatialWriteContract
    private let spatialMaintenanceWrite: any SoundscapeIOSData.SpatialMaintenanceWriteContract

    init(spatialRead: any SoundscapeIOSData.SpatialReadContract,
         spatialWrite: any SoundscapeIOSData.SpatialWriteContract,
         spatialMaintenanceWrite: any SoundscapeIOSData.SpatialMaintenanceWriteContract) {
        self.spatialRead = spatialRead
        self.spatialWrite = spatialWrite
        self.spatialMaintenanceWrite = spatialMaintenanceWrite
    }

    func routes() async -> [Route] { await spatialRead.routes() }
    func route(byKey key: String) async -> Route? { await spatialRead.route(byKey: key) }
    func routeMetadata(byKey key: String) async -> RouteReadMetadata? { await spatialRead.routeMetadata(byKey: key) }
    func routes(containingMarkerID markerID: String) async -> [Route] { await spatialRead.routes(containingMarkerID: markerID) }
    func routeParameters(byKey key: String, context: RouteParameters.Context) async -> RouteParameters? { await spatialRead.routeParameters(byKey: key, context: context) }
    func routeParametersForBackup() async -> [RouteParameters] { await spatialRead.routeParametersForBackup() }
    func referenceEntity(byID id: String) async -> ReferenceEntity? { await spatialRead.referenceEntity(byID: id) }
    func referenceCallout(byID id: String) async -> ReferenceCalloutReadData? { await spatialRead.referenceCallout(byID: id) }
    func distanceToClosestLocation(forMarkerID id: String, from location: SSGeoLocation) async -> Double? { await spatialRead.distanceToClosestLocation(forMarkerID: id, from: location) }
    func referenceMetadata(byID id: String) async -> ReferenceReadMetadata? { await spatialRead.referenceMetadata(byID: id) }
    func referenceMetadata(byEntityKey key: String) async -> ReferenceReadMetadata? { await spatialRead.referenceMetadata(byEntityKey: key) }
    func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? { await spatialRead.referenceEntity(byEntityKey: key) }
    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? { await spatialRead.referenceEntity(byCoordinate: coordinate) }
    func referenceEntities() async -> [ReferenceEntity] { await spatialRead.referenceEntities() }
    func referenceEntities(near coordinate: SSGeoCoordinate, rangeMeters: Double) async -> [ReferenceEntity] { await spatialRead.referenceEntities(near: coordinate, rangeMeters: rangeMeters) }
    func markerParameters(byID id: String) async -> MarkerParameters? { await spatialRead.markerParameters(byID: id) }
    func markerParameters(byCoordinate coordinate: SSGeoCoordinate) async -> MarkerParameters? { await spatialRead.markerParameters(byCoordinate: coordinate) }
    func markerParameters(byEntityKey key: String) async -> MarkerParameters? { await spatialRead.markerParameters(byEntityKey: key) }
    func markerParametersForBackup() async -> [MarkerParameters] { await spatialRead.markerParametersForBackup() }
    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? { await spatialRead.referenceEntity(byGenericLocation: location) }
    func recentlySelectedPOIs() async -> [POI] { await spatialRead.recentlySelectedPOIs() }
    func poi(byKey key: String) async -> POI? { await spatialRead.poi(byKey: key) }
    func road(byKey key: String) async -> Road? { await spatialRead.road(byKey: key) }
    func roadType(forKey key: String) async -> String? { await spatialRead.roadType(forKey: key) }
    func roadIsRoundabout(forKey key: String) async -> Bool { await spatialRead.roadIsRoundabout(forKey: key) }
    func roadCoordinates(forKey key: String) async -> [SSGeoCoordinate]? { await spatialRead.roadCoordinates(forKey: key) }
    func intersections(forRoadKey key: String) async -> [SoundscapeIOSData.Intersection] { await spatialRead.intersections(forRoadKey: key) }
    func roads(forIntersectionKey key: String) async -> [Road] { await spatialRead.roads(forIntersectionKey: key) }
    func tileSnapshots(around location: SSGeoLocation, radiusMeters: Double, zoomLevel: UInt) async -> [SpatialDataTileSnapshot] {
        await spatialRead.tileSnapshots(around: location, radiusMeters: radiusMeters, zoomLevel: zoomLevel)
    }
    func tiles(forDestinations: Bool, forReferences: Bool, at zoomLevel: UInt, destination: ReferenceEntity?) async -> Set<VectorTile> {
        await spatialRead.tiles(forDestinations: forDestinations, forReferences: forReferences, at: zoomLevel, destination: destination)
    }
    func genericLocations(near location: SSGeoLocation, rangeMeters: Double?) async -> [POI] {
        await spatialRead.genericLocations(near: location, rangeMeters: rangeMeters)
    }
    func addRoute(_ route: Route) async throws { try await spatialWrite.addRoute(route) }
    func markRouteSelected(id: String) async throws { try await spatialWrite.markRouteSelected(id: id) }
    func deleteRoute(id: String) async throws { try await spatialWrite.deleteRoute(id: id) }
    func updateRoute(_ route: Route) async throws { try await spatialWrite.updateRoute(route) }
    func addReferenceEntity(entityKey: String, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        try await spatialWrite.addReferenceEntity(entityKey: entityKey, nickname: nickname, estimatedAddress: estimatedAddress, annotation: annotation)
    }
    func addReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        try await spatialWrite.addReferenceEntity(location: location, nickname: nickname, estimatedAddress: estimatedAddress, annotation: annotation)
    }
    func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String {
        try await spatialWrite.addTemporaryReferenceEntity(entityKey: entityKey, estimatedAddress: estimatedAddress)
    }
    func addTemporaryReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?) async throws -> String {
        try await spatialWrite.addTemporaryReferenceEntity(location: location, nickname: nickname, estimatedAddress: estimatedAddress)
    }
    func updateReferenceEntity(id: String, location: SSGeoCoordinate?, nickname: String?, estimatedAddress: String?, annotation: String?) async throws {
        try await spatialWrite.updateReferenceEntity(id: id, location: location, nickname: nickname, estimatedAddress: estimatedAddress, annotation: annotation)
    }
    func markReferenceEntitySelected(id: String) async throws { try await spatialWrite.markReferenceEntitySelected(id: id) }
    func setReferenceEntityTemporary(id: String, temporary: Bool) async throws { try await spatialWrite.setReferenceEntityTemporary(id: id, temporary: temporary) }
    func markPointOfInterestSelected(entityKey: String) async throws { try await spatialWrite.markPointOfInterestSelected(entityKey: entityKey) }
    func removeReferenceEntity(id: String) async throws { try await spatialWrite.removeReferenceEntity(id: id) }
    func importReferenceEntityFromCloud(markerParameters: MarkerParameters, entity: POI) async throws {
        try await spatialMaintenanceWrite.importReferenceEntityFromCloud(markerParameters: markerParameters, entity: entity)
    }
    func removeTemporaryReferenceEntities() async throws { try await spatialMaintenanceWrite.removeTemporaryReferenceEntities() }
    func removeAllReferenceEntities() async throws { try await spatialMaintenanceWrite.removeAllReferenceEntities() }
    func clearNewReferenceEntitiesAndRoutes() async throws { try await spatialMaintenanceWrite.clearNewReferenceEntitiesAndRoutes() }
    func cleanCorruptReferenceEntities() async throws { try await spatialMaintenanceWrite.cleanCorruptReferenceEntities() }
    func importRouteFromCloud(_ route: Route) async throws { try await spatialMaintenanceWrite.importRouteFromCloud(route) }
    func removeAllRoutes() async throws { try await spatialMaintenanceWrite.removeAllRoutes() }
}

@MainActor
enum DataContractRegistry {
    private static var installedDefaults: DataContractDefaults?
    private static var configuredSpatialData: (any SoundscapeIOSData.SpatialDataContract)?

    static var spatialData: any SoundscapeIOSData.SpatialDataContract {
        configuredSpatialData ?? makeDefaultSpatialData()
    }

    static func installDefaults(
        spatialRead: any SoundscapeIOSData.SpatialReadContract,
        spatialWriteFactory: @escaping (any SoundscapeIOSData.SpatialReadContract) -> any SoundscapeIOSData.SpatialWriteContract,
        spatialMaintenanceWriteFactory: @escaping (any SoundscapeIOSData.SpatialReadContract) -> any SoundscapeIOSData.SpatialMaintenanceWriteContract
    ) {
        installedDefaults = DataContractDefaults(
            spatialRead: spatialRead,
            spatialWriteFactory: spatialWriteFactory,
            spatialMaintenanceWriteFactory: spatialMaintenanceWriteFactory
        )
        configuredSpatialData = nil
    }

    static func configure(spatialData: any SoundscapeIOSData.SpatialDataContract) {
        configuredSpatialData = spatialData
    }

    static func resetForTesting() {
        configuredSpatialData = nil
    }

    static func configureWithRealmDefaults() {
        let userDataStore = requireUserDataStore()
        let spatialRead = GRDBSpatialReadContract(userDataStore: userDataStore)
        let spatialWrite = RealmSpatialWriteContract(spatialRead: spatialRead)
        let spatialMaintenanceWrite = RealmSpatialMaintenanceWriteContract(spatialRead: spatialRead)

        installDefaults(
            spatialRead: spatialRead,
            spatialWriteFactory: { _ in spatialWrite },
            spatialMaintenanceWriteFactory: { _ in spatialMaintenanceWrite }
        )
        StorageServiceRegistry.configureWithRealmDefaults(userDataStore: userDataStore)
    }

    private static func makeDefaultSpatialData() -> any SoundscapeIOSData.SpatialDataContract {
        let defaults = requireInstalledDefaults()
        let spatialRead = defaults.spatialRead
        let spatialWrite = defaults.spatialWriteFactory(spatialRead)
        let spatialMaintenanceWrite = defaults.spatialMaintenanceWriteFactory(spatialRead)

        return CompositeSpatialDataContract(
            spatialRead: spatialRead,
            spatialWrite: spatialWrite,
            spatialMaintenanceWrite: spatialMaintenanceWrite
        )
    }

    private static func requireInstalledDefaults() -> DataContractDefaults {
        guard let installedDefaults else {
            preconditionFailure("DataContractRegistry defaults were used before installation")
        }

        return installedDefaults
    }
}

@MainActor
private func requireUserDataStore() -> GRDBUserDataStore {
    do {
        let preparedUserDataStore = try GRDBUserDataStore()
        _ = try preparedUserDataStore.importRealmUserDataIfNeeded()
        return preparedUserDataStore
    } catch {
        preconditionFailure("Unable to prepare required GRDB user-data store: \(error)")
    }
}
