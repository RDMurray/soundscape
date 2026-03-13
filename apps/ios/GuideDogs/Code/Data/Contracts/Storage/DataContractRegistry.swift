//
//  DataContractRegistry.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import SSGeo
import SoundscapeIOSData

@MainActor
private struct DataContractDefaults {
    let spatialRead: SpatialReadContract
    let spatialWriteFactory: (SpatialReadContract) -> SpatialWriteContract
    let spatialMaintenanceWriteFactory: (SpatialReadContract) -> SpatialMaintenanceWriteContract
}

@MainActor
private struct DataContractConfiguration {
    let spatialData: SpatialDataContract?
    let spatialRead: SpatialReadContract?
    let spatialWrite: SpatialWriteContract?
    let spatialMaintenanceWrite: SpatialMaintenanceWriteContract?
}

@MainActor
private struct ResolvedDataContracts {
    let spatialData: SpatialDataContract
    let spatialRead: SpatialReadContract
    let spatialWrite: SpatialWriteContract
    let spatialMaintenanceWrite: SpatialMaintenanceWriteContract
}

@MainActor
struct CompositeSpatialDataContract: SpatialDataContract {
    private let spatialRead: SpatialReadContract
    private let spatialWrite: SpatialWriteContract
    private let spatialMaintenanceWrite: SpatialMaintenanceWriteContract

    init(spatialRead: SpatialReadContract,
         spatialWrite: SpatialWriteContract,
         spatialMaintenanceWrite: SpatialMaintenanceWriteContract) {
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
    func estimatedAddress(near location: SSGeoLocation) async -> EstimatedAddressReadData? { await spatialRead.estimatedAddress(near: location) }
    func referenceEntities(near coordinate: SSGeoCoordinate, rangeMeters: Double) async -> [ReferenceEntity] { await spatialRead.referenceEntities(near: coordinate, rangeMeters: rangeMeters) }
    func markerParameters(byID id: String) async -> MarkerParameters? { await spatialRead.markerParameters(byID: id) }
    func markerParameters(byCoordinate coordinate: SSGeoCoordinate) async -> MarkerParameters? { await spatialRead.markerParameters(byCoordinate: coordinate) }
    func markerParameters(byEntityKey key: String) async -> MarkerParameters? { await spatialRead.markerParameters(byEntityKey: key) }
    func markerParametersForBackup() async -> [MarkerParameters] { await spatialRead.markerParametersForBackup() }
    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? { await spatialRead.referenceEntity(byGenericLocation: location) }
    func recentlySelectedPOIs() async -> [POI] { await spatialRead.recentlySelectedPOIs() }
    func poi(byKey key: String) async -> POI? { await spatialRead.poi(byKey: key) }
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
    func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
        try await spatialMaintenanceWrite.materializePointOfInterest(from: location)
    }
    func removeTemporaryReferenceEntities() async throws { try await spatialMaintenanceWrite.removeTemporaryReferenceEntities() }
    func removeAllReferenceEntities() async throws { try await spatialMaintenanceWrite.removeAllReferenceEntities() }
    func clearNewReferenceEntitiesAndRoutes() async throws { try await spatialMaintenanceWrite.clearNewReferenceEntitiesAndRoutes() }
    func cleanCorruptReferenceEntities() async throws { try await spatialMaintenanceWrite.cleanCorruptReferenceEntities() }
    func importRouteFromCloud(_ route: Route) async throws { try await spatialMaintenanceWrite.importRouteFromCloud(route) }
    func removeAllRoutes() async throws { try await spatialMaintenanceWrite.removeAllRoutes() }
    func restoreCachedAddresses(_ addresses: [AddressCacheRecord]) async throws { try await spatialMaintenanceWrite.restoreCachedAddresses(addresses) }
}

@MainActor
enum DataContractRegistry {
    private static var installedDefaults: DataContractDefaults?
    private static var configuredContracts: DataContractConfiguration?

    static var spatialData: SpatialDataContract {
        activeContracts.spatialData
    }

    @available(*, deprecated, message: "Use spatialData")
    static var spatialRead: SpatialReadContract {
        activeContracts.spatialRead
    }

    @available(*, deprecated, message: "Use spatialData")
    static var spatialWrite: SpatialWriteContract {
        activeContracts.spatialWrite
    }

    @available(*, deprecated, message: "Use spatialData")
    static var spatialMaintenanceWrite: SpatialMaintenanceWriteContract {
        activeContracts.spatialMaintenanceWrite
    }

    static func installDefaults(
        spatialRead: SpatialReadContract,
        spatialWriteFactory: @escaping (SpatialReadContract) -> SpatialWriteContract,
        spatialMaintenanceWriteFactory: @escaping (SpatialReadContract) -> SpatialMaintenanceWriteContract
    ) {
        let defaults = DataContractDefaults(spatialRead: spatialRead,
                                            spatialWriteFactory: spatialWriteFactory,
                                            spatialMaintenanceWriteFactory: spatialMaintenanceWriteFactory)
        installedDefaults = defaults
        configuredContracts = nil
    }

    static func configure(spatialData: SpatialDataContract) {
        configuredContracts = DataContractConfiguration(spatialData: spatialData,
                                                        spatialRead: nil,
                                                        spatialWrite: nil,
                                                        spatialMaintenanceWrite: nil)
    }

    @available(*, deprecated, message: "Use configure(spatialData:)")
    static func configure(
        spatialRead: SpatialReadContract,
        spatialWrite: SpatialWriteContract? = nil,
        spatialMaintenanceWrite: SpatialMaintenanceWriteContract? = nil
    ) {
        configuredContracts = DataContractConfiguration(spatialData: nil,
                                                        spatialRead: spatialRead,
                                                        spatialWrite: spatialWrite,
                                                        spatialMaintenanceWrite: spatialMaintenanceWrite)
    }

    static func resetForTesting() {
        configuredContracts = nil
    }

    private static var activeContracts: ResolvedDataContracts {
        if let spatialData = configuredContracts?.spatialData {
            return ResolvedDataContracts(spatialData: spatialData,
                                         spatialRead: spatialData,
                                         spatialWrite: spatialData,
                                         spatialMaintenanceWrite: spatialData)
        }

        let defaults = requireInstalledDefaults()
        let spatialRead = configuredContracts?.spatialRead ?? defaults.spatialRead
        let spatialWrite = configuredContracts?.spatialWrite ?? defaults.spatialWriteFactory(spatialRead)
        let spatialMaintenanceWrite = configuredContracts?.spatialMaintenanceWrite ?? defaults.spatialMaintenanceWriteFactory(spatialRead)

        return ResolvedDataContracts(spatialData: CompositeSpatialDataContract(spatialRead: spatialRead,
                                                                               spatialWrite: spatialWrite,
                                                                               spatialMaintenanceWrite: spatialMaintenanceWrite),
                                     spatialRead: spatialRead,
                                     spatialWrite: spatialWrite,
                                     spatialMaintenanceWrite: spatialMaintenanceWrite)
    }

    private static func requireInstalledDefaults() -> DataContractDefaults {
        guard let installedDefaults else {
            preconditionFailure("DataContractRegistry defaults were used before installation")
        }

        return installedDefaults
    }
}
