//
//  DataContractRegistry.swift
//  UnitTests
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSData
import struct SSDataDomain.ReferenceEntity
@testable import SoundscapeIOSRealm
@testable import Soundscape

@MainActor
protocol SpatialGraphReadContract {
    func road(byKey key: String) async -> Road?
    func roadType(forKey key: String) async -> String?
    func roadIsRoundabout(forKey key: String) async -> Bool
    func roadCoordinates(forKey key: String) async -> [SSGeoCoordinate]?
    func intersections(forRoadKey key: String) async -> [SoundscapeIOSData.Intersection]
    func roads(forIntersectionKey key: String) async -> [Road]
    func tileSnapshots(around location: SSGeoLocation, radiusMeters: Double, zoomLevel: UInt) async -> [SpatialDataTileSnapshot]
}

@MainActor
protocol SpatialRouteReadContract {
    func routes() async -> [Route]
    func route(byKey key: String) async -> Route?
    func routeMetadata(byKey key: String) async -> RouteReadMetadata?
    func routes(containingMarkerID markerID: String) async -> [Route]
    func routeParameters(byKey key: String, context: RouteParameters.Context) async -> RouteParameters?
    func routeParametersForBackup() async -> [RouteParameters]
}

@MainActor
protocol SpatialReferenceReadContract {
    func referenceEntity(byID id: String) async -> ReferenceEntity?
    func referenceCallout(byID id: String) async -> ReferenceCalloutReadData?
    func distanceToClosestLocation(forMarkerID id: String, from location: SSGeoLocation) async -> Double?
    func referenceMetadata(byID id: String) async -> ReferenceReadMetadata?
    func referenceMetadata(byEntityKey key: String) async -> ReferenceReadMetadata?
    func referenceEntity(byEntityKey key: String) async -> ReferenceEntity?
    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity?
    func referenceEntities() async -> [ReferenceEntity]
    func referenceEntities(near coordinate: SSGeoCoordinate, rangeMeters: Double) async -> [ReferenceEntity]
}

@MainActor
protocol SpatialReferenceMarkerReadContract {
    func markerParameters(byID id: String) async -> MarkerParameters?
    func markerParameters(byCoordinate coordinate: SSGeoCoordinate) async -> MarkerParameters?
    func markerParameters(byEntityKey key: String) async -> MarkerParameters?
    func markerParametersForBackup() async -> [MarkerParameters]
}

@MainActor
protocol SpatialPointOfInterestReadContract {
    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity?
    func recentlySelectedPOIs() async -> [POI]
    func poi(byKey key: String) async -> POI?
}

@MainActor
protocol SpatialTileReadContract {
    func tiles(forDestinations: Bool,
               forReferences: Bool,
               at zoomLevel: UInt,
               destination: ReferenceEntity?) async -> Set<VectorTile>
    func genericLocations(near location: SSGeoLocation, rangeMeters: Double?) async -> [POI]
}

@MainActor
protocol SpatialReadContract: SpatialRouteReadContract,
                              SpatialReferenceReadContract,
                              SpatialReferenceMarkerReadContract,
                              SpatialPointOfInterestReadContract,
                              SpatialTileReadContract,
                              SpatialGraphReadContract {}

@MainActor
protocol SpatialRouteWriteContract {
    func addRoute(_ route: Route) async throws
    func markRouteSelected(id: String) async throws
    func deleteRoute(id: String) async throws
    func updateRoute(_ route: Route) async throws
}

@MainActor
protocol SpatialReferenceWriteContract {
    func addReferenceEntity(entityKey: String,
                            nickname: String?,
                            estimatedAddress: String?,
                            annotation: String?) async throws -> String
    func addReferenceEntity(location: GenericLocation,
                            nickname: String?,
                            estimatedAddress: String?,
                            annotation: String?) async throws -> String
    func addTemporaryReferenceEntity(entityKey: String,
                                     estimatedAddress: String?) async throws -> String
    func addTemporaryReferenceEntity(location: GenericLocation,
                                     nickname: String?,
                                     estimatedAddress: String?) async throws -> String
    func updateReferenceEntity(id: String,
                               location: SSGeoCoordinate?,
                               nickname: String?,
                               estimatedAddress: String?,
                               annotation: String?) async throws
    func markReferenceEntitySelected(id: String) async throws
    func setReferenceEntityTemporary(id: String, temporary: Bool) async throws
    func markPointOfInterestSelected(entityKey: String) async throws
    func removeReferenceEntity(id: String) async throws
}

@MainActor
protocol SpatialWriteContract: SpatialRouteWriteContract, SpatialReferenceWriteContract {}

@MainActor
protocol SpatialRouteMaintenanceWriteContract {
    func importRouteFromCloud(_ route: Route) async throws
    func removeAllRoutes() async throws
}

@MainActor
protocol SpatialReferenceMaintenanceWriteContract {
    func importReferenceEntityFromCloud(markerParameters: MarkerParameters, entity: POI) async throws
    func removeTemporaryReferenceEntities() async throws
    func removeAllReferenceEntities() async throws
    func clearNewReferenceEntitiesAndRoutes() async throws
    func cleanCorruptReferenceEntities() async throws
}

@MainActor
protocol SpatialMaintenanceWriteContract: SpatialRouteMaintenanceWriteContract,
                                          SpatialReferenceMaintenanceWriteContract {}

@MainActor
protocol SpatialDataContract: SpatialReadContract,
                              SpatialWriteContract,
                              SpatialMaintenanceWriteContract {}

@MainActor
private struct DataContractDefaults {
    let spatialRead: any SpatialReadContract
    let spatialWriteFactory: (any SpatialReadContract) -> any SpatialWriteContract
    let spatialMaintenanceWriteFactory: (any SpatialReadContract) -> any SpatialMaintenanceWriteContract
}

@MainActor
struct CompositeSpatialDataContract: SpatialDataContract {
    private let spatialRead: any SpatialReadContract
    private let spatialWrite: any SpatialWriteContract
    private let spatialMaintenanceWrite: any SpatialMaintenanceWriteContract

    init(spatialRead: any SpatialReadContract,
         spatialWrite: any SpatialWriteContract,
         spatialMaintenanceWrite: any SpatialMaintenanceWriteContract) {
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
    private static var configuredSpatialData: (any SpatialDataContract)?

    static var spatialData: any SpatialDataContract {
        configuredSpatialData ?? makeDefaultSpatialData()
    }

    static func installDefaults(
        spatialRead: any SpatialReadContract,
        spatialWriteFactory: @escaping (any SpatialReadContract) -> any SpatialWriteContract,
        spatialMaintenanceWriteFactory: @escaping (any SpatialReadContract) -> any SpatialMaintenanceWriteContract
    ) {
        installedDefaults = DataContractDefaults(
            spatialRead: spatialRead,
            spatialWriteFactory: spatialWriteFactory,
            spatialMaintenanceWriteFactory: spatialMaintenanceWriteFactory
        )
        configuredSpatialData = nil
    }

    static func configure(spatialData: any SpatialDataContract) {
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
        AppContext.shared.installDataServices(makeRealmBackedDataServices(userDataStore: userDataStore))
    }

    private static func makeDefaultSpatialData() -> any SpatialDataContract {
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
        let preparedUserDataStore = try RealmGRDBUserDataStore.openDefaultStore()
        _ = try RealmGRDBUserDataStore.importRealmUserDataIfNeeded(into: preparedUserDataStore)
        return preparedUserDataStore
    } catch {
        preconditionFailure("Unable to prepare required GRDB user-data store: \(error)")
    }
}
