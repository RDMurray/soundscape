//
//  ContractBridgeRealmSupport.swift
//  UnitTests
//
//  Copyright (c) Soundscape Community Contributers.
//

import CoreLocation
import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSData
@testable import SoundscapeIOSRealm
@testable import Soundscape

@MainActor
struct GRDBSpatialReadContract: SpatialReadContract {
    private let routeStorage: GRDBRouteStorageService
    private let referenceStorage: GRDBReferenceStorageService
    private let pointOfInterestStorage: GRDBPointOfInterestStorageService
    private let spatialGraphRead: GRDBSpatialGraphReadService
    private let cacheService: GRDBSpatialCacheMaintenanceService

    init(userDataStore: GRDBUserDataStore) {
        let cacheService = GRDBSpatialCacheMaintenanceService()
        let cacheReadService = GRDBSpatialCacheReadService(cacheService: cacheService)
        let estimatedAddressService = GRDBEstimatedAddressService(
            cacheReadService: cacheReadService,
            cacheService: cacheService,
            reverseGeocode: GRDBEstimatedAddressService.liveReverseGeocode
        )
        let resolvePointOfInterestByKey: @MainActor (String) async -> POI? = { key in
            cacheReadService.resolvedPointOfInterest(byKey: key)
        }
        var routeStorage: GRDBRouteStorageService!
        var referenceStorage: GRDBReferenceStorageService!

        routeStorage = GRDBRouteStorageService(
            store: userDataStore,
            resolvePointOfInterestByKey: resolvePointOfInterestByKey,
            markerParametersByID: { markerID in
                await referenceStorage.markerParameters(byID: markerID)
            },
            persistedWaypointMarkerID: { waypoint in
                try await referenceStorage.persistedWaypointMarkerID(for: waypoint)
            }
        )
        referenceStorage = GRDBReferenceStorageService(
            store: userDataStore,
            cacheReadService: cacheReadService,
            cacheService: cacheService,
            resolvePointOfInterestByKey: resolvePointOfInterestByKey,
            updateWaypointInAllRoutesForMarkerID: { markerID in
                try await routeStorage.updateWaypointInAllRoutes(markerId: markerID)
            },
            removeWaypointFromAllRoutesForMarkerID: { markerID in
                try await routeStorage.removeWaypointFromAllRoutes(markerId: markerID)
            }
        )
        self.routeStorage = routeStorage
        self.referenceStorage = referenceStorage
        self.pointOfInterestStorage = GRDBPointOfInterestStorageService(
            cacheReadService: cacheReadService,
            cacheService: cacheService,
            estimatedAddressService: estimatedAddressService
        )
        self.spatialGraphRead = GRDBSpatialGraphReadService(store: userDataStore, cacheReadService: cacheReadService)
        self.cacheService = cacheService
    }

    func routes() async -> [Route] {
        await routeStorage.routes()
    }

    func route(byKey key: String) async -> Route? {
        await routeStorage.route(byID: key)
    }

    func routeMetadata(byKey key: String) async -> RouteReadMetadata? {
        await routeStorage.routeMetadata(byID: key)
    }

    func routeParameters(byKey key: String, context: RouteParameters.Context) async -> RouteParameters? {
        await routeStorage.routeParameters(byID: key, context: context)
    }

    func routeParametersForBackup() async -> [RouteParameters] {
        await routeStorage.routeParametersForBackup()
    }

    func routes(containingMarkerID markerID: String) async -> [Route] {
        await routeStorage.routes().filter { route in
            route.waypoints.contains { $0.markerId == markerID }
        }
    }

    func referenceEntity(byID id: String) async -> ReferenceEntity? {
        await referenceStorage.referenceEntity(byID: id)
    }

    func referenceCallout(byID id: String) async -> ReferenceCalloutReadData? {
        guard let marker = await referenceEntity(byID: id) else {
            return nil
        }

        let pointOfInterest = await resolvedPointOfInterest(for: marker)
        let name = marker.nickname ?? pointOfInterest.localizedName
        return ReferenceCalloutReadData(name: name, superCategory: pointOfInterest.superCategory)
    }

    func distanceToClosestLocation(forMarkerID id: String, from location: SSGeoLocation) async -> Double? {
        guard let marker = await referenceEntity(byID: id) else {
            return nil
        }

        let pointOfInterest = await resolvedPointOfInterest(for: marker)
        return pointOfInterest.distanceToClosestLocation(from: clLocation(from: location))
    }

    func referenceMetadata(byID id: String) async -> ReferenceReadMetadata? {
        guard let referenceEntity = await referenceEntity(byID: id) else {
            return nil
        }

        return ReferenceReadMetadata(id: referenceEntity.id, lastUpdatedDate: referenceEntity.lastUpdatedDate)
    }

    func referenceMetadata(byEntityKey key: String) async -> ReferenceReadMetadata? {
        guard let referenceEntity = await referenceEntity(byEntityKey: key) else {
            return nil
        }

        return ReferenceReadMetadata(id: referenceEntity.id, lastUpdatedDate: referenceEntity.lastUpdatedDate)
    }

    func markerParameters(byID id: String) async -> MarkerParameters? {
        guard let marker = await referenceEntity(byID: id) else {
            return nil
        }

        let resolvedMarker = await referenceEntity(byCoordinate: marker.coordinate) ?? marker
        return MarkerParameters(marker: resolvedMarker, markerID: id)
    }

    func markerParameters(byCoordinate coordinate: SSGeoCoordinate) async -> MarkerParameters? {
        guard let marker = await referenceEntity(byCoordinate: coordinate) else {
            return nil
        }

        return MarkerParameters(marker: marker)
    }

    func markerParameters(byEntityKey key: String) async -> MarkerParameters? {
        guard let marker = await referenceEntity(byEntityKey: key) else {
            return nil
        }

        return MarkerParameters(marker: marker)
    }

    func markerParametersForBackup() async -> [MarkerParameters] {
        await referenceStorage.markerParametersForBackup()
    }

    func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? {
        await referenceStorage.referenceEntity(byEntityKey: key)
    }

    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? {
        await referenceStorage.referenceEntity(byCoordinate: coordinate)
    }

    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? {
        await referenceStorage.referenceEntity(byGenericLocation: location)
    }

    func referenceEntities() async -> [ReferenceEntity] {
        await referenceStorage.referenceEntities()
    }

    func cachedAddressRecords() async -> [AddressCacheRecord] {
        await referenceStorage.cachedAddressRecords()
    }

    func recentlySelectedPOIs() async -> [POI] {
        await pointOfInterestStorage.recentlySelectedPointsOfInterest()
    }

    func referenceEntities(near coordinate: SSGeoCoordinate, rangeMeters: Double) async -> [ReferenceEntity] {
        await spatialGraphRead.markersNear(clCoordinate(from: coordinate), range: rangeMeters)
    }

    func poi(byKey key: String) async -> POI? {
        await pointOfInterestStorage.pointOfInterest(byKey: key)
    }

    func road(byKey key: String) async -> Road? {
        await spatialGraphRead.road(byKey: key)
    }

    func roadType(forKey key: String) async -> String? {
        await spatialGraphRead.roadType(forKey: key)
    }

    func roadIsRoundabout(forKey key: String) async -> Bool {
        await spatialGraphRead.roadIsRoundabout(forKey: key)
    }

    func roadCoordinates(forKey key: String) async -> [SSGeoCoordinate]? {
        await spatialGraphRead.roadCoordinates(forKey: key)?.map { coordinate in
            SSGeoCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
        }
    }

    func intersections(forRoadKey key: String) async -> [SoundscapeIOSData.Intersection] {
        await spatialGraphRead.intersections(forRoadKey: key)
    }

    func roads(forIntersectionKey key: String) async -> [Road] {
        await spatialGraphRead.roads(forIntersectionKey: key)
    }

    func tileSnapshots(around location: SSGeoLocation, radiusMeters: Double, zoomLevel: UInt) async -> [SpatialDataTileSnapshot] {
        await spatialGraphRead.tileSnapshots(around: clLocation(from: location), radius: radiusMeters, zoomLevel: zoomLevel)
    }

    func tiles(forDestinations: Bool, forReferences: Bool, at zoomLevel: UInt, destination: ReferenceEntity?) async -> Set<VectorTile> {
        cacheService.trackedTiles(
            at: zoomLevel,
            destinationCoordinate: forDestinations ? destination.map { clCoordinate(from: $0.coordinate) } : nil
        )
    }

    func genericLocations(near location: SSGeoLocation, rangeMeters: Double?) async -> [POI] {
        await spatialGraphRead.genericLocations(near: clLocation(from: location), range: rangeMeters)
    }
}

@MainActor
struct ContractBackedSpatialGraphReadService {
    private let spatialRead: any SpatialReadContract

    init(spatialRead: any SpatialReadContract) {
        self.spatialRead = spatialRead
    }

    func pointOfInterest(byKey key: String?) async -> POI? {
        guard let key else {
            return nil
        }

        return await spatialRead.poi(byKey: key)
    }

    func road(byKey key: String) async -> Road? {
        await spatialRead.road(byKey: key)
    }

    func roadType(forKey key: String) async -> String? {
        await spatialRead.roadType(forKey: key)
    }

    func roadIsRoundabout(forKey key: String) async -> Bool {
        await spatialRead.roadIsRoundabout(forKey: key)
    }

    func intersections(forRoadKey key: String) async -> [SoundscapeIOSData.Intersection] {
        await spatialRead.intersections(forRoadKey: key)
    }

    func roads(forIntersectionKey key: String) async -> [Road] {
        await spatialRead.roads(forIntersectionKey: key)
    }

    func roadCoordinates(forKey key: String) async -> [CLLocationCoordinate2D]? {
        await spatialRead.roadCoordinates(forKey: key)?.map { clCoordinate(from: $0) }
    }

    func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) async -> [ReferenceEntity] {
        await spatialRead.referenceEntities(near: ssGeoCoordinate(from: coordinate), rangeMeters: range)
    }

    func tileSnapshots(around location: CLLocation,
                       radius: CLLocationDistance,
                       zoomLevel: UInt) async -> [SpatialDataTileSnapshot] {
        await spatialRead.tileSnapshots(around: ssGeoLocation(from: location), radiusMeters: radius, zoomLevel: zoomLevel)
    }

    func genericLocations(near location: CLLocation, range: CLLocationDistance?) async -> [POI] {
        await spatialRead.genericLocations(near: ssGeoLocation(from: location), rangeMeters: range)
    }
}

@MainActor
struct ContractBackedRouteStorageService {
    private let spatialRead: any SpatialReadContract
    private let spatialWrite: any SpatialWriteContract
    private let spatialMaintenanceWrite: any SpatialMaintenanceWriteContract

    init(
        spatialRead: any SpatialReadContract,
        spatialWrite: any SpatialWriteContract,
        spatialMaintenanceWrite: any SpatialMaintenanceWriteContract
    ) {
        self.spatialRead = spatialRead
        self.spatialWrite = spatialWrite
        self.spatialMaintenanceWrite = spatialMaintenanceWrite
    }

    func routes() async -> [Route] {
        await spatialRead.routes()
    }

    func routeIDs(sortedBy sortOrder: StorageListSortOrder, userLocation: SSGeoLocation?) async -> [String] {
        let routes = await routes()

        guard sortOrder == .distance else {
            return routes
                .sorted { $0.name < $1.name }
                .map(\.id)
        }

        let referenceLocation = userLocation ?? SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 0.0, longitude: 0.0))
        let routeDistances: [(id: String, distance: Double)] = await withTaskGroup(of: (id: String, distance: Double).self) { group in
            for route in routes {
                group.addTask {
                    guard let start = route.waypoints.ordered.first else {
                        return (id: route.id, distance: Double.greatestFiniteMagnitude)
                    }

                    let distance = await spatialRead.distanceToClosestLocation(forMarkerID: start.markerId,
                                                                               from: referenceLocation)
                        ?? Double.greatestFiniteMagnitude

                    return (id: route.id, distance: distance)
                }
            }

            return await group.reduce(into: []) { results, routeDistance in
                results.append(routeDistance)
            }
        }

        return routeDistances
            .sorted { $0.distance < $1.distance }
            .map(\.id)
    }

    func route(byID id: String) async -> Route? {
        await spatialRead.route(byKey: id)
    }

    func routeMetadata(byID id: String) async -> RouteReadMetadata? {
        await spatialRead.routeMetadata(byKey: id)
    }

    func routeParameters(byID id: String, context: RouteParameters.Context) async -> RouteParameters? {
        await spatialRead.routeParameters(byKey: id, context: context)
    }

    func routeParameters(for route: Route, context: RouteParameters.Context) async -> RouteParameters? {
        await RouteParameters(route: route, context: context, using: spatialRead)
    }

    func routeParametersForBackup() async -> [RouteParameters] {
        await spatialRead.routeParametersForBackup()
    }

    func firstWaypointCoordinate(for waypoints: [RouteWaypointParameters]) async -> CLLocationCoordinate2D? {
        await Route.firstWaypointCoordinate(for: waypoints, using: spatialRead)
    }

    func containsRoute(id: String) async -> Bool {
        await route(byID: id) != nil
    }

    func addRoute(_ request: RoutePersistenceRequest) async throws {
        try await spatialWrite.addRoute(request.bridgeRoute())
    }

    func updateRoute(id: String, with request: RoutePersistenceRequest) async throws {
        try await spatialWrite.updateRoute(request.bridgeRoute(id: id))
    }

    func importRoute(_ route: Route, with request: RoutePersistenceRequest) async throws {
        try await spatialWrite.addRoute(request.bridgeApplied(to: route))
    }

    func importRouteFromCloud(_ route: Route) async throws {
        try await spatialMaintenanceWrite.importRouteFromCloud(route)
    }

    func markRouteSelected(id: String) async throws {
        try await spatialWrite.markRouteSelected(id: id)
    }

    func deleteRoute(id: String) async throws {
        try await spatialWrite.deleteRoute(id: id)
    }

    func removeAllRoutes() async throws {
        try await spatialMaintenanceWrite.removeAllRoutes()
    }
}

@MainActor
struct ContractBackedReferenceStorageService {
    private let spatialRead: any SpatialReadContract
    private let spatialWrite: any SpatialWriteContract
    private let spatialMaintenanceWrite: any SpatialMaintenanceWriteContract
    private let cachedAddressRecordsResolver: () async -> [AddressCacheRecord]
    private let restoreCachedAddressesHandler: ([AddressCacheRecord]) async throws -> Void

    init(
        spatialRead: any SpatialReadContract,
        spatialWrite: any SpatialWriteContract,
        spatialMaintenanceWrite: any SpatialMaintenanceWriteContract,
        cachedAddressRecords: @escaping () async -> [AddressCacheRecord],
        restoreCachedAddresses: @escaping ([AddressCacheRecord]) async throws -> Void
    ) {
        self.spatialRead = spatialRead
        self.spatialWrite = spatialWrite
        self.spatialMaintenanceWrite = spatialMaintenanceWrite
        self.cachedAddressRecordsResolver = cachedAddressRecords
        self.restoreCachedAddressesHandler = restoreCachedAddresses
    }

    func referenceEntities() async -> [ReferenceEntity] {
        await spatialRead.referenceEntities()
    }

    func referenceEntity(byID id: String) async -> ReferenceEntity? {
        await spatialRead.referenceEntity(byID: id)
    }

    func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? {
        await spatialRead.referenceEntity(byEntityKey: key)
    }

    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? {
        await spatialRead.referenceEntity(byCoordinate: coordinate)
    }

    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? {
        await spatialRead.referenceEntity(byGenericLocation: location)
    }

    func referenceMetadata(byID id: String) async -> ReferenceReadMetadata? {
        await spatialRead.referenceMetadata(byID: id)
    }

    func markerParameters(byID id: String) async -> MarkerParameters? {
        await spatialRead.markerParameters(byID: id)
    }

    func markerParameters(for entity: POI) async -> MarkerParameters? {
        await MarkerParameters(entity: entity, using: spatialRead)
    }

    func markerParametersForBackup() async -> [MarkerParameters] {
        await spatialRead.markerParametersForBackup()
    }

    func cachedAddressRecords() async -> [AddressCacheRecord] {
        await cachedAddressRecordsResolver()
    }

    func referenceMetadataExists(id: String) async -> Bool {
        await referenceMetadata(byID: id) != nil
    }

    func routeNames(containingMarkerID markerID: String) async -> [String] {
        await spatialRead.routes(containingMarkerID: markerID)
            .sorted { $0.name < $1.name }
            .map(\.name)
    }

    func addReferenceEntity(entityKey: String,
                            nickname: String?,
                            estimatedAddress: String?,
                            annotation: String?) async throws -> String {
        try await spatialWrite.addReferenceEntity(entityKey: entityKey,
                                                  nickname: nickname,
                                                  estimatedAddress: estimatedAddress,
                                                  annotation: annotation)
    }

    func addReferenceEntity(location: GenericLocation,
                            nickname: String?,
                            estimatedAddress: String?,
                            annotation: String?) async throws -> String {
        try await spatialWrite.addReferenceEntity(location: location,
                                                  nickname: nickname,
                                                  estimatedAddress: estimatedAddress,
                                                  annotation: annotation)
    }

    func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String {
        try await spatialWrite.addTemporaryReferenceEntity(entityKey: entityKey,
                                                           estimatedAddress: estimatedAddress)
    }

    func addTemporaryReferenceEntity(location: GenericLocation,
                                     nickname: String?,
                                     estimatedAddress: String?) async throws -> String {
        try await spatialWrite.addTemporaryReferenceEntity(location: location,
                                                           nickname: nickname,
                                                           estimatedAddress: estimatedAddress)
    }

    func updateReferenceEntity(
        id: String,
        location: SSGeoCoordinate?,
        nickname: String?,
        estimatedAddress: String?,
        annotation: String?
    ) async throws {
        try await spatialWrite.updateReferenceEntity(id: id,
                                                     location: location,
                                                     nickname: nickname,
                                                     estimatedAddress: estimatedAddress,
                                                     annotation: annotation)
    }

    func importReferenceEntityFromCloud(markerParameters: MarkerParameters, entity: POI) async throws {
        try await spatialMaintenanceWrite.importReferenceEntityFromCloud(markerParameters: markerParameters,
                                                                        entity: entity)
    }

    func markReferenceEntitySelected(id: String) async throws {
        try await spatialWrite.markReferenceEntitySelected(id: id)
    }

    func setReferenceEntityTemporary(id: String, temporary: Bool) async throws {
        try await spatialWrite.setReferenceEntityTemporary(id: id, temporary: temporary)
    }

    func removeReferenceEntity(id: String) async throws {
        try await spatialWrite.removeReferenceEntity(id: id)
    }

    func removeTemporaryReferenceEntities() async throws {
        try await spatialMaintenanceWrite.removeTemporaryReferenceEntities()
    }

    func removeAllReferenceEntities() async throws {
        try await spatialMaintenanceWrite.removeAllReferenceEntities()
    }

    func restoreCachedAddresses(_ addresses: [AddressCacheRecord]) async throws {
        try await restoreCachedAddressesHandler(addresses)
    }

    func cleanCorruptReferenceEntities() async throws {
        try await spatialMaintenanceWrite.cleanCorruptReferenceEntities()
    }

    func clearNewReferenceEntitiesAndRoutes() async throws {
        try await spatialMaintenanceWrite.clearNewReferenceEntitiesAndRoutes()
    }
}

@MainActor
struct ContractBackedPointOfInterestStorageService {
    private let spatialRead: any SpatialReadContract
    private let spatialWrite: any SpatialWriteContract
    private let estimatedAddressResolver: (SSGeoLocation) async -> EstimatedAddressReadData?
    private let materializePointOfInterestHandler: (LocationParameters) async throws -> POI

    init(
        spatialRead: any SpatialReadContract,
        spatialWrite: any SpatialWriteContract,
        estimatedAddressResolver: @escaping (SSGeoLocation) async -> EstimatedAddressReadData?,
        materializePointOfInterest: @escaping (LocationParameters) async throws -> POI
    ) {
        self.spatialRead = spatialRead
        self.spatialWrite = spatialWrite
        self.estimatedAddressResolver = estimatedAddressResolver
        self.materializePointOfInterestHandler = materializePointOfInterest
    }

    func pointOfInterest(byKey key: String) async -> POI? {
        await spatialRead.poi(byKey: key)
    }

    func recentlySelectedPointsOfInterest() async -> [POI] {
        await spatialRead.recentlySelectedPOIs()
    }

    func estimatedAddress(near location: SSGeoLocation) async -> EstimatedAddressReadData? {
        await estimatedAddressResolver(location)
    }

    func markPointOfInterestSelected(entityKey: String) async throws {
        try await spatialWrite.markPointOfInterestSelected(entityKey: entityKey)
    }

    func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
        try await materializePointOfInterestHandler(location)
    }
}

@MainActor
extension ContractBackedSpatialGraphReadService {
    func storageSpatialGraph() -> StorageSpatialGraph {
        StorageSpatialGraph(
            backingServiceType: Self.self,
            pointOfInterestByKey: pointOfInterest(byKey:),
            roadByKey: road(byKey:),
            roadTypeForKey: roadType(forKey:),
            roadIsRoundaboutForKey: roadIsRoundabout(forKey:),
            intersectionsForRoadKey: intersections(forRoadKey:),
            roadsForIntersectionKey: roads(forIntersectionKey:),
            roadCoordinatesForKey: roadCoordinates(forKey:),
            markersNearCoordinate: markersNear(_:range:),
            tileSnapshotsAroundLocation: tileSnapshots(around:radius:zoomLevel:),
            genericLocationsNearLocation: genericLocations(near:range:)
        )
    }
}

@MainActor
extension ContractBackedRouteStorageService {
    func storageRoutes(
        reversedRouteFactory: @escaping (Route) async throws -> Route?
    ) -> StorageRoutes {
        StorageRoutes(
            backingServiceType: Self.self,
            routes: routes,
            routeIDs: routeIDs(sortedBy:userLocation:),
            routeByID: route(byID:),
            routeMetadataByID: routeMetadata(byID:),
            routeParametersByID: routeParameters(byID:context:),
            routeParametersForRoute: routeParameters(for:context:),
            routeParametersForBackup: routeParametersForBackup,
            firstWaypointCoordinate: firstWaypointCoordinate(for:),
            containsRoute: containsRoute(id:),
            addRoute: addRoute(_:),
            updateRoute: updateRoute(id:with:),
            importRoute: importRoute(_:with:),
            importRouteFromCloud: importRouteFromCloud(_:),
            markRouteSelected: markRouteSelected(id:),
            deleteRoute: deleteRoute(id:),
            removeAllRoutes: removeAllRoutes,
            reversedRouteFactory: reversedRouteFactory
        )
    }
}

@MainActor
extension ContractBackedReferenceStorageService {
    func storageReferences() -> StorageReferences {
        StorageReferences(
            backingServiceType: Self.self,
            referenceEntities: referenceEntities,
            referenceEntityByID: referenceEntity(byID:),
            referenceEntityByEntityKey: referenceEntity(byEntityKey:),
            referenceEntityByCoordinate: referenceEntity(byCoordinate:),
            referenceEntityByGenericLocation: referenceEntity(byGenericLocation:),
            referenceMetadataByID: referenceMetadata(byID:),
            markerParametersByID: markerParameters(byID:),
            markerParametersForEntity: markerParameters(for:),
            markerParametersForBackup: markerParametersForBackup,
            cachedAddressRecords: cachedAddressRecords,
            referenceMetadataExists: referenceMetadataExists(id:),
            routeNamesContainingMarkerID: routeNames(containingMarkerID:),
            addReferenceEntityByKey: addReferenceEntity(entityKey:nickname:estimatedAddress:annotation:),
            addReferenceEntityLocation: addReferenceEntity(location:nickname:estimatedAddress:annotation:),
            addTemporaryReferenceEntityByKey: addTemporaryReferenceEntity(entityKey:estimatedAddress:),
            addTemporaryReferenceEntityLocation: addTemporaryReferenceEntity(location:nickname:estimatedAddress:),
            updateReferenceEntity: updateReferenceEntity(id:location:nickname:estimatedAddress:annotation:),
            importReferenceEntityFromCloud: importReferenceEntityFromCloud(markerParameters:entity:),
            markReferenceEntitySelected: markReferenceEntitySelected(id:),
            setReferenceEntityTemporary: setReferenceEntityTemporary(id:temporary:),
            removeReferenceEntity: removeReferenceEntity(id:),
            removeTemporaryReferenceEntities: removeTemporaryReferenceEntities,
            removeAllReferenceEntities: removeAllReferenceEntities,
            restoreCachedAddresses: restoreCachedAddresses(_:),
            cleanCorruptReferenceEntities: cleanCorruptReferenceEntities,
            clearNewReferenceEntitiesAndRoutes: clearNewReferenceEntitiesAndRoutes
        )
    }
}

@MainActor
extension ContractBackedPointOfInterestStorageService {
    func storagePointsOfInterest() -> StoragePointsOfInterest {
        StoragePointsOfInterest(
            backingServiceType: Self.self,
            pointOfInterestByKey: pointOfInterest(byKey:),
            recentlySelectedPointsOfInterest: recentlySelectedPointsOfInterest,
            estimatedAddressNearLocation: estimatedAddress(near:),
            markPointOfInterestSelected: markPointOfInterestSelected(entityKey:),
            materializePointOfInterest: materializePointOfInterest(from:)
        )
    }
}

extension MarkerParameters {
    @MainActor
    init?(markerId: String, using spatialRead: any SpatialReadContract) async {
        guard let parameters = await spatialRead.markerParameters(byID: markerId) else {
            return nil
        }

        self = parameters
    }

    @MainActor
    init?(entity: POI, using spatialRead: any SpatialReadContract) async {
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

extension RouteParameters {
    @MainActor
    init?(route: Route, context: Context, using spatialRead: any SpatialReadContract) async {
        let id = route.id
        let name = route.name
        let routeDescription = route.routeDescription
        var waypoints: [RouteWaypointParameters] = []
        waypoints.reserveCapacity(route.waypoints.count)

        for waypoint in route.waypoints {
            let marker = await spatialRead.markerParameters(byID: waypoint.markerId)
            waypoints.append(RouteWaypointParameters(index: waypoint.index, markerId: waypoint.markerId, marker: marker))
        }

        let createdDate = context == .backup ? route.createdDate : nil
        let lastUpdatedDate = context == .backup ? route.lastUpdatedDate : nil
        let lastSelectedDate = context == .backup ? route.lastSelectedDate : nil

        guard context == .backup || waypoints.contains(where: { $0.marker == nil }) == false else {
            return nil
        }

        self.init(id: id,
                  name: name,
                  routeDescription: routeDescription,
                  waypoints: waypoints,
                  createdDate: createdDate,
                  lastUpdatedDate: lastUpdatedDate,
                  lastSelectedDate: lastSelectedDate)
    }
}

@MainActor
extension Route {
    private static func addReferenceEntity(for waypoint: RouteWaypoint,
                                           telemetryContext: String?,
                                           notify: Bool,
                                           using spatialRead: any SpatialReadContract) async throws -> String? {
        if let marker = await spatialRead.referenceEntity(byID: waypoint.markerId) {
            try await RealmReferenceEntity.update(id: marker.id,
                                                  location: clCoordinate(from: marker.coordinate),
                                                  nickname: marker.nickname,
                                                  address: marker.estimatedAddress,
                                                  annotation: marker.annotation,
                                                  context: telemetryContext,
                                                  isTemp: false,
                                                  using: spatialRead)
            return marker.id
        }

        guard let importedReferenceEntity = waypoint.importedReferenceEntity else {
            return nil
        }

        if let entityKey = importedReferenceEntity.entityKey {
            return try await RealmReferenceEntity.add(entityKey: entityKey,
                                                      nickname: importedReferenceEntity.nickname,
                                                      estimatedAddress: importedReferenceEntity.estimatedAddress,
                                                      annotation: importedReferenceEntity.annotation,
                                                      context: telemetryContext,
                                                      notify: notify,
                                                      using: spatialRead)
        }

        let location = GenericLocation(coordinate: importedReferenceEntity.coordinate,
                                       name: importedReferenceEntity.nickname ?? "",
                                       address: importedReferenceEntity.estimatedAddress)
        return try await RealmReferenceEntity.add(location: location,
                                                  nickname: importedReferenceEntity.nickname,
                                                  estimatedAddress: importedReferenceEntity.estimatedAddress,
                                                  annotation: importedReferenceEntity.annotation,
                                                  temporary: false,
                                                  context: telemetryContext,
                                                  notify: notify,
                                                  using: spatialRead)
    }

    static func createReversedRoute(
        from route: Route,
        using spatialRead: any SpatialReadContract,
        spatialWrite: any SpatialWriteContract
    ) async throws -> Route? {
        if let reversedId = route.reversedRouteId,
           let existing = await spatialRead.route(byKey: reversedId) {
            return existing
        }

        guard !route.waypoints.isEmpty else {
            return nil
        }

        let existingRoutes = await spatialRead.routes()
        let reversedWaypoints = route.waypoints.ordered.reversed().enumerated().map { index, waypoint -> RouteWaypoint in
            var reversed = waypoint
            reversed.index = index
            return reversed
        }
        let firstWaypointCoordinate: CLLocationCoordinate2D?
        if let first = reversedWaypoints.ordered.first,
           let marker = await spatialRead.referenceEntity(byID: first.markerId) {
            firstWaypointCoordinate = CLLocationCoordinate2D(latitude: marker.latitude,
                                                             longitude: marker.longitude)
        } else {
            firstWaypointCoordinate = reversedWaypoints.ordered.first?.importedReferenceEntity.map { entity in
                CLLocationCoordinate2D(latitude: entity.coordinate.latitude,
                                       longitude: entity.coordinate.longitude)
            }
        }
        let reversedName = GDLocalizedString("routes.reverse_name_format", route.name)
        var reversed = Route(name: reversedName,
                             description: route.routeDescription,
                             waypoints: reversedWaypoints,
                             firstWaypointCoordinate: firstWaypointCoordinate)

        var finalName = reversedName
        var index = 2

        while let existing = existingRoutes.first(where: { $0.name == finalName }) {
            if existing.waypoints.ordered.map(\.markerId) == reversed.waypoints.ordered.map(\.markerId) {
                return existing
            }

            finalName = "\(reversedName) (\(index))"
            index += 1
        }

        reversed.name = finalName

        var original = route

        try await spatialWrite.addRoute(reversed)

        original.reversedRouteId = reversed.id
        reversed.reversedRouteId = original.id

        try await spatialWrite.updateRoute(original)
        try await spatialWrite.updateRoute(reversed)

        return await spatialRead.route(byKey: reversed.id) ?? reversed
    }

    static func add(_ route: Route,
                    firstWaypointCoordinate: CLLocationCoordinate2D? = nil,
                    using spatialRead: any SpatialReadContract) async throws {
        var persistedRoute = route

        for index in persistedRoute.waypoints.indices {
            guard let markerID = try await addReferenceEntity(for: persistedRoute.waypoints[index],
                                                              telemetryContext: "add_route",
                                                              notify: false,
                                                              using: spatialRead) else {
                continue
            }

            persistedRoute.waypoints[index].markerId = markerID
        }

        let resolvedFirstWaypointCoordinate: CLLocationCoordinate2D?
        if let firstWaypointCoordinate {
            resolvedFirstWaypointCoordinate = firstWaypointCoordinate
        } else {
            resolvedFirstWaypointCoordinate = await self.firstWaypointCoordinate(for: persistedRoute.waypoints, using: spatialRead)
        }
        try importFromCloud(persistedRoute, firstWaypointCoordinate: resolvedFirstWaypointCoordinate)
    }

    static func update(id: String,
                       name: String,
                       description: String?,
                       waypoints: [RouteWaypoint],
                       firstWaypointCoordinate: CLLocationCoordinate2D? = nil,
                       reversedRouteId: String? = nil,
                       using spatialRead: any SpatialReadContract) async throws {
        let resolvedFirstWaypointCoordinate: CLLocationCoordinate2D?
        if let firstWaypointCoordinate {
            resolvedFirstWaypointCoordinate = firstWaypointCoordinate
        } else {
            resolvedFirstWaypointCoordinate = await self.firstWaypointCoordinate(for: waypoints, using: spatialRead)
        }

        try update(id: id,
                   name: name,
                   description: description,
                   waypoints: waypoints,
                   firstWaypointCoordinate: resolvedFirstWaypointCoordinate,
                   reversedRouteId: reversedRouteId)
    }

    static func firstWaypointCoordinate(
        for waypoints: [RouteWaypoint],
        using spatialRead: any SpatialReadContract
    ) async -> CLLocationCoordinate2D? {
        guard let first = waypoints.ordered.first else {
            return nil
        }

        if let marker = await spatialRead.referenceEntity(byID: first.markerId) {
            return clCoordinate(from: marker.coordinate)
        }

        guard let coordinate = first.importedReferenceEntity?.coordinate else {
            return nil
        }

        return clCoordinate(from: coordinate)
    }

    static func firstWaypointCoordinate(
        for waypoints: [RouteWaypointParameters],
        using spatialRead: any SpatialReadContract
    ) async -> CLLocationCoordinate2D? {
        guard let first = waypoints.min(by: { $0.index < $1.index }) else {
            return nil
        }

        if let markerCoordinate = first.marker?.location.coordinate {
            return CLLocationCoordinate2D(latitude: markerCoordinate.latitude,
                                          longitude: markerCoordinate.longitude)
        }

        guard let marker = await spatialRead.referenceEntity(byID: first.markerId) else {
            return nil
        }

        return CLLocationCoordinate2D(latitude: marker.latitude,
                                      longitude: marker.longitude)
    }

    static func asyncObjectKeys(
        sortedBy sortOrder: StorageListSortOrder,
        using spatialRead: any SpatialReadContract
    ) async -> [String] {
        let routes = await spatialRead.routes()

        guard sortOrder == .distance else {
            return routes
                .sorted { $0.name < $1.name }
                .map(\.id)
        }

        let userLocation = AppContext.shared.geolocationManager.location ?? CLLocation(latitude: 0.0, longitude: 0.0)
        let routeDistances: [(id: String, distance: CLLocationDistance)] = await withTaskGroup(
            of: (id: String, distance: CLLocationDistance).self
        ) { group in
            for route in routes {
                group.addTask {
                    guard let start = route.waypoints.ordered.first else {
                        return (id: route.id, distance: CLLocationDistance.greatestFiniteMagnitude)
                    }

                    let referenceLocation = SSGeoLocation(
                        coordinate: SSGeoCoordinate(latitude: userLocation.coordinate.latitude,
                                                    longitude: userLocation.coordinate.longitude)
                    )
                    let distance = await spatialRead.distanceToClosestLocation(forMarkerID: start.markerId,
                                                                               from: referenceLocation)
                        ?? CLLocationDistance.greatestFiniteMagnitude

                    return (id: route.id, distance: distance)
                }
            }

            return await group.reduce(into: []) { results, routeDistance in
                results.append(routeDistance)
            }
        }

        return routeDistances
            .sorted { $0.distance < $1.distance }
            .map(\.id)
    }

    private static func removeWaypoint(from route: Route,
                                       markerId: String,
                                       using spatialRead: any SpatialReadContract) async throws {
        guard let index = route.waypoints.firstIndex(where: { $0.markerId == markerId }) else {
            return
        }

        var waypoints = route.waypoints
        let waypointIndex = waypoints[index].index
        waypoints.remove(at: index)

        for index in waypoints.indices where waypoints[index].index > waypointIndex {
            waypoints[index].index -= 1
        }

        try await update(id: route.id,
                         name: route.name,
                         description: route.routeDescription,
                         waypoints: waypoints,
                         using: spatialRead)
    }

    private static func routesContaining(markerId: String,
                                         using spatialRead: any SpatialReadContract) async -> [Route] {
        await spatialRead.routes(containingMarkerID: markerId)
    }

    static func removeWaypointFromAllRoutes(markerId: String,
                                            using spatialRead: any SpatialReadContract) async throws {
        let routesContainingMarker = await routesContaining(markerId: markerId,
                                                            using: spatialRead)

        for route in routesContainingMarker {
            try await removeWaypoint(from: route, markerId: markerId, using: spatialRead)
        }
    }

    static func updateWaypointInAllRoutes(markerId: String,
                                          using spatialRead: any SpatialReadContract) async throws {
        let routesContainingMarker = await routesContaining(markerId: markerId,
                                                            using: spatialRead)

        for route in routesContainingMarker {
            guard route.waypoints.ordered.first?.markerId == markerId else {
                continue
            }

            try await update(id: route.id,
                             name: route.name,
                             description: route.routeDescription,
                             waypoints: route.waypoints,
                             using: spatialRead)
        }
    }
}

@MainActor
extension Array where Element == RouteWaypoint {
    func locationDetails(using spatialRead: any SpatialReadContract) async -> [LocationDetail] {
        var details: [LocationDetail] = []

        for waypoint in self {
            if let importedReferenceEntity = waypoint.importedReferenceEntity {
                details.append(LocationDetail(marker: importedReferenceEntity))
                continue
            }

            guard let marker = await spatialRead.referenceEntity(byID: waypoint.markerId) else {
                continue
            }

            details.append(LocationDetail(marker: marker))
        }

        return details
    }
}

@MainActor
extension RealmReferenceEntity {
    static func importFromCloud(markerParameters: MarkerParameters,
                                entity: POI,
                                using spatialRead: any SpatialReadContract) async throws {
        guard let referenceEntity = RealmReferenceEntity(markerParameters: markerParameters, entity: entity) else {
            throw ReferenceEntityError.cannotAddMarker
        }

        let markerID = referenceEntity.id
        let database = try RealmHelper.getDatabaseRealm()

        try database.write {
            database.add(referenceEntity, update: .modified)
        }

        try await Route.updateWaypointInAllRoutes(markerId: markerID, using: spatialRead)
    }

    static func add(entityKey: String,
                    nickname: String? = nil,
                    estimatedAddress: String? = nil,
                    annotation: String? = nil,
                    temporary: Bool = false,
                    context: String? = nil,
                    notify: Bool = true,
                    using spatialRead: any SpatialReadContract) async throws -> String {
        if let existingMarker = await spatialRead.referenceEntity(byEntityKey: entityKey) {
            try await update(id: existingMarker.id,
                             nickname: nickname,
                             address: estimatedAddress,
                             annotation: annotation,
                             context: context,
                             isTemp: temporary,
                             using: spatialRead)
            return existingMarker.id
        }

        guard let entity = await spatialRead.poi(byKey: entityKey) else {
            throw ReferenceEntityError.entityDoesNotExist
        }

        let markerID = try addBridgeReferenceEntity(for: entity,
                                                    entityKey: entityKey,
                                                    nickname: nickname,
                                                    estimatedAddress: estimatedAddress,
                                                    annotation: annotation,
                                                    temporary: temporary,
                                                    context: context,
                                                    notify: notify)

        let markerParameters = !temporary
            ? try bridgeMarkerParametersForCloudStore(markerID: markerID, pointOfInterest: entity)
            : nil
        let telemetryType: ReferenceEntityRuntime.AddedTelemetryType? = temporary
            ? nil
            : (entity is Address ? .address : .poi)
        ReferenceEntityRuntime.didPersistAddedReferenceEntity(id: markerID,
                                                              type: telemetryType,
                                                              includesAnnotation: annotation?.isEmpty == false,
                                                              context: context,
                                                              notify: notify,
                                                              markerParameters: markerParameters)

        return markerID
    }

    static func update(entity: RealmReferenceEntity,
                       location: CLLocationCoordinate2D? = nil,
                       nickname: String?,
                       address: String?,
                       annotation: String?,
                       context: String? = nil,
                       isTemp: Bool,
                       using spatialRead: any SpatialReadContract) async throws {
        var locationChanged = false
        if let location, !coordinatesApproximatelyEqual(location, entity.coordinate) {
            locationChanged = true
        }

        if entity.nickname == nickname,
           entity.estimatedAddress == address,
           entity.annotation == annotation,
           entity.isTemp == isTemp,
           !locationChanged {
            return
        }

        let originalEntityKey = entity.entityKey
        let updateDate = Date()

        var resolvedNickname = nickname
        var resolvedPOI: POI?
        if locationChanged,
           nickname == nil,
           let entityKey = entity.entityKey {
            resolvedPOI = await spatialRead.poi(byKey: entityKey)
            resolvedNickname = resolvedPOI?.localizedName
        }

        try update(entity: entity,
                   location: location,
                   nickname: resolvedNickname,
                   address: address,
                   annotation: annotation,
                   context: context,
                   isTemp: isTemp,
                   updateRoutesSynchronously: false,
                   preservePOINameOnLocationChange: false,
                   updateDate: updateDate,
                   updatePOILastSelectedViaStore: false,
                   updateCloudSynchronously: false,
                   dispatchRuntimeUpdateSynchronously: false)

        if !locationChanged,
           let entityKey = originalEntityKey {
            resolvedPOI = try await updatePOILastSelectedDate(forEntityKey: entityKey,
                                                              to: updateDate,
                                                              using: spatialRead)
        }

        let markerParameters = !isTemp
            ? await markerParametersForCloudUpdate(entity: entity,
                                                   resolvedPOI: resolvedPOI,
                                                   using: spatialRead)
            : nil
        ReferenceEntityRuntime.didPersistUpdatedReferenceEntity(id: entity.id,
                                                                includesAnnotation: entity.annotation?.isEmpty == false,
                                                                context: context,
                                                                markerParameters: markerParameters)

        if locationChanged {
            try await Route.updateWaypointInAllRoutes(markerId: entity.id, using: spatialRead)
        }
    }

    static func update(id: String,
                       location: CLLocationCoordinate2D? = nil,
                       nickname: String?,
                       address: String?,
                       annotation: String?,
                       context: String? = nil,
                       isTemp: Bool,
                       using spatialRead: any SpatialReadContract) async throws {
        let database = try RealmHelper.getDatabaseRealm()

        guard let entity = database.object(ofType: RealmReferenceEntity.self, forPrimaryKey: id) else {
            return
        }

        try await update(entity: entity,
                         location: location,
                         nickname: nickname,
                         address: address,
                         annotation: annotation,
                         context: context,
                         isTemp: isTemp,
                         using: spatialRead)
    }

    static func add(location: GenericLocation,
                    nickname: String? = nil,
                    estimatedAddress: String? = nil,
                    annotation: String? = nil,
                    temporary: Bool = false,
                    context: String? = nil,
                    notify: Bool = true,
                    using spatialRead: any SpatialReadContract) async throws -> String {
        if let existingMarker = await spatialRead.referenceEntity(byGenericLocation: location) {
            let tempStatusMatches = existingMarker.isTemp == temporary
            let propertiesMatch = existingMarker.nickname == nickname &&
                existingMarker.estimatedAddress == estimatedAddress &&
                existingMarker.annotation == annotation
            let shouldDowngradeMarker = !existingMarker.isTemp && temporary && propertiesMatch

            if tempStatusMatches || shouldDowngradeMarker {
                try await update(id: existingMarker.id,
                                 nickname: nickname,
                                 address: estimatedAddress,
                                 annotation: annotation,
                                 context: context,
                                 isTemp: temporary,
                                 using: spatialRead)
            }

            return existingMarker.id
        }

        return try addBridgeReferenceEntityForLocation(location,
                                                       nickname: nickname,
                                                       estimatedAddress: estimatedAddress,
                                                       annotation: annotation,
                                                       temporary: temporary,
                                                       context: context,
                                                       notify: notify)
    }

    static func remove(id: String, using spatialRead: any SpatialReadContract) async throws {
        let database = try RealmHelper.getDatabaseRealm()
        let persistedEntity = database.object(ofType: RealmReferenceEntity.self, forPrimaryKey: id)

        if try await ReferenceEntityRuntime.prepareToRemoveReferenceEntity(id: id,
                                                                           entityKey: persistedEntity.map(\.entityKey)) == .retainedAsTemporaryDestination {
            return
        }

        guard let entity = persistedEntity else {
            return
        }

        try await Route.removeWaypointFromAllRoutes(markerId: id, using: spatialRead)

        ReferenceEntityRuntime.willDeletePersistedReferenceEntity(id: entity.id)

        try database.write {
            database.delete(entity)
        }

        syncBridgeReferences(deletedReferenceIDs: [id])

        ReferenceEntityRuntime.didDeletePersistedReferenceEntity(id: id)
    }

    static func cleanCorruptEntities(using spatialRead: any SpatialReadContract) async throws {
        let entities = try RealmHelper.getDatabaseRealm().objects(RealmReferenceEntity.self).filter("isTemp == false")
        let candidates = entities.map { entity in
            (id: entity.id, entityKey: entity.entityKey, nickname: entity.nickname)
        }
        var corruptIDs: [String] = []

        for candidate in candidates {
            guard candidate.nickname == nil else {
                continue
            }

            if let entityKey = candidate.entityKey,
               await spatialRead.poi(byKey: entityKey) != nil {
                continue
            }

            corruptIDs.append(candidate.id)
        }

        for id in corruptIDs {
            try await remove(id: id, using: spatialRead)
        }
    }

    private static func updatePOILastSelectedDate(forEntityKey entityKey: String,
                                                  to date: Date,
                                                  using spatialRead: any SpatialReadContract) async throws -> POI? {
        _ = spatialRead
        return try GRDBSpatialCacheMaintenanceService().persistPointOfInterestSelectionDate(date, forKey: entityKey)
    }

    private static func markerParametersForCloudUpdate(entity: RealmReferenceEntity,
                                                       resolvedPOI: POI?,
                                                       using spatialRead: any SpatialReadContract) async -> MarkerParameters? {
        let cloudPOI: POI?
        if let resolvedPOI {
            cloudPOI = resolvedPOI
        } else {
            cloudPOI = await resolvedCloudPOI(for: entity, using: spatialRead)
        }

        if let poi = cloudPOI {
            return MarkerParameters(entity: poi,
                                    markerId: entity.id,
                                    estimatedAddress: entity.estimatedAddress,
                                    nickname: entity.nickname,
                                    annotation: entity.annotation,
                                    lastUpdatedDate: entity.lastUpdatedDate)
        }

        let fallbackName = entity.nickname ?? entity.estimatedAddress ?? ""
        let fallbackPOI = GenericLocation(coordinate: entity.geoCoordinate,
                                          name: fallbackName,
                                          address: entity.estimatedAddress)
        return MarkerParameters(entity: fallbackPOI,
                                markerId: entity.id,
                                estimatedAddress: entity.estimatedAddress,
                                nickname: entity.nickname,
                                annotation: entity.annotation,
                                lastUpdatedDate: entity.lastUpdatedDate)
    }

    private static func resolvedCloudPOI(for entity: RealmReferenceEntity,
                                         using spatialRead: any SpatialReadContract) async -> POI? {
        guard let entityKey = entity.entityKey else {
            return nil
        }

        return await spatialRead.poi(byKey: entityKey)
    }

    private static func addBridgeReferenceEntity(
        for entity: POI,
        entityKey: String,
        nickname: String?,
        estimatedAddress: String?,
        annotation: String?,
        temporary: Bool,
        context: String?,
        notify: Bool
    ) throws -> String {
        let database = try RealmHelper.getDatabaseRealm()

        var address = estimatedAddress
        if let addressEntity = entity as? Address {
            address = addressEntity.addressLine
        }

        let reference = RealmReferenceEntity(coordinate: entity.centroidCoordinate,
                                             entityKey: entityKey,
                                             name: nickname,
                                             estimatedAddress: address,
                                             annotation: annotation,
                                             temp: temporary)
        reference.lastUpdatedDate = Date()

        if let lastSelectedDate = reference.lastSelectedDate {
            _ = try GRDBSpatialCacheMaintenanceService().persistPointOfInterestSelectionDate(lastSelectedDate,
                                                                                             forKey: entityKey)
        }

        try database.write {
            database.add(reference, update: .modified)
        }

        syncBridgeReferences(referenceIDs: [reference.id])

        return reference.id
    }

    private static func bridgeMarkerParametersForCloudStore(markerID: String,
                                                            pointOfInterest: POI) throws -> MarkerParameters? {
        guard let persistedMarker = entity(byID: markerID) else {
            return nil
        }

        return bridgeMarkerParametersForCloudStore(marker: persistedMarker, entity: pointOfInterest)
    }

    private static func bridgeMarkerParametersForCloudStore(marker: RealmReferenceEntity,
                                                            entity: POI) -> MarkerParameters? {
        MarkerParameters(entity: entity,
                         markerId: marker.id,
                         estimatedAddress: marker.estimatedAddress,
                         nickname: marker.nickname,
                         annotation: marker.annotation,
                         lastUpdatedDate: marker.lastUpdatedDate)
    }

    private static func addBridgeReferenceEntityForLocation(_ location: GenericLocation,
                                                            nickname: String?,
                                                            estimatedAddress: String?,
                                                            annotation: String?,
                                                            temporary: Bool,
                                                            context: String?,
                                                            notify: Bool) throws -> String {
        let database = try RealmHelper.getDatabaseRealm()

        let name: String?
        if let nickname, nickname.isEmpty == false {
            name = nickname
        } else {
            name = location.name
        }

        let address: String?
        if let addressLine = location.addressLine, addressLine.isEmpty == false {
            address = addressLine
        } else {
            address = estimatedAddress
        }

        let reference = RealmReferenceEntity(location: location,
                                             name: name,
                                             estimatedAddress: address,
                                             annotation: annotation,
                                             temp: temporary)
        reference.lastUpdatedDate = Date()

        try database.write {
            database.add(reference, update: .modified)
        }

        syncBridgeReferences(referenceIDs: [reference.id])

        let markerParameters = !temporary
            ? bridgeMarkerParametersForCloudStore(marker: reference, entity: location)
            : nil
        let telemetryType: ReferenceEntityRuntime.AddedTelemetryType? = temporary ? nil : .genericLocation
        ReferenceEntityRuntime.didPersistAddedReferenceEntity(id: reference.id,
                                                              type: telemetryType,
                                                              includesAnnotation: reference.annotation?.isEmpty == false,
                                                              context: context,
                                                              notify: notify,
                                                              markerParameters: markerParameters)

        return reference.id
    }

    private static func syncBridgeReferences(referenceIDs: [String] = [], deletedReferenceIDs: [String] = []) {
        guard let store = try? RealmGRDBUserDataStore.openDefaultStore() else {
            return
        }

        for referenceID in Set(referenceIDs) {
            guard let reference = entity(byID: referenceID)?.domainEntity else {
                continue
            }

            do {
                try store.persistReference(reference)
            } catch {
                RealmBackendSupportRuntime.logAppError("Unable to mirror reference entity \(referenceID) into GRDB: \(error)")
            }
        }

        for referenceID in Set(deletedReferenceIDs) {
            do {
                _ = try store.deleteReference(id: referenceID)
            } catch {
                RealmBackendSupportRuntime.logAppError("Unable to remove deleted reference entity \(referenceID) from GRDB: \(error)")
            }
        }
    }
}

@MainActor
struct RealmSpatialWriteContract: SpatialWriteContract {
    private let spatialRead: any SpatialReadContract

    init(spatialRead: any SpatialReadContract) {
        self.spatialRead = spatialRead
    }

    func addRoute(_ route: Route) async throws {
        let firstWaypointCoordinate = await resolveFirstWaypointCoordinate(for: route, using: spatialRead)
        try await Route.add(route,
                            firstWaypointCoordinate: firstWaypointCoordinate,
                            using: spatialRead)
    }

    func markRouteSelected(id: String) async throws {
        try Route.updateLastSelectedDate(id: id)
    }

    func deleteRoute(id: String) async throws {
        try Route.delete(id)
    }

    func updateRoute(_ route: Route) async throws {
        let firstWaypointCoordinate = await resolveFirstWaypointCoordinate(for: route,
                                                                           using: spatialRead)
        try Route.update(id: route.id,
                         name: route.name,
                         description: route.routeDescription,
                         waypoints: route.waypoints,
                         firstWaypointCoordinate: firstWaypointCoordinate,
                         reversedRouteId: route.reversedRouteId)
    }

    func addReferenceEntity(entityKey: String, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        try await RealmReferenceEntity.add(entityKey: entityKey,
                                           nickname: nickname,
                                           estimatedAddress: estimatedAddress,
                                           annotation: annotation,
                                           context: nil,
                                           using: spatialRead)
    }

    func addReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        try await RealmReferenceEntity.add(location: location,
                                           nickname: nickname,
                                           estimatedAddress: estimatedAddress,
                                           annotation: annotation,
                                           temporary: false,
                                           context: nil,
                                           using: spatialRead)
    }

    func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String {
        try await RealmReferenceEntity.add(entityKey: entityKey,
                                           nickname: nil,
                                           estimatedAddress: estimatedAddress,
                                           annotation: nil,
                                           temporary: true,
                                           context: nil,
                                           using: spatialRead)
    }

    func addTemporaryReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?) async throws -> String {
        try await RealmReferenceEntity.add(location: location,
                                           nickname: nickname,
                                           estimatedAddress: estimatedAddress,
                                           annotation: nil,
                                           temporary: true,
                                           context: nil,
                                           using: spatialRead)
    }

    func updateReferenceEntity(id: String, location: SSGeoCoordinate?, nickname: String?, estimatedAddress: String?, annotation: String?) async throws {
        try await RealmReferenceEntity.update(id: id,
                                              location: location.map { clCoordinate(from: $0) },
                                              nickname: nickname,
                                              address: estimatedAddress,
                                              annotation: annotation,
                                              context: nil,
                                              isTemp: false,
                                              using: spatialRead)
    }

    func markReferenceEntitySelected(id: String) async throws {
        try RealmReferenceEntity.markSelected(id: id)
    }

    func setReferenceEntityTemporary(id: String, temporary: Bool) async throws {
        try RealmReferenceEntity.setTemporary(id: id, temporary: temporary)
    }

    func markPointOfInterestSelected(entityKey: String) async throws {
        _ = try GRDBSpatialCacheMaintenanceService().persistPointOfInterestSelectionDate(forKey: entityKey)
    }

    func removeReferenceEntity(id: String) async throws {
        try await RealmReferenceEntity.remove(id: id, using: spatialRead)
    }

    private func resolveFirstWaypointCoordinate(for route: Route,
                                                using spatialRead: any SpatialReadContract) async -> CLLocationCoordinate2D? {
        await Route.firstWaypointCoordinate(for: route.waypoints, using: spatialRead)
    }
}

@MainActor
struct RealmSpatialMaintenanceWriteContract: SpatialMaintenanceWriteContract {
    private let spatialRead: any SpatialReadContract
    private let cacheService: GRDBSpatialCacheMaintenanceService

    init(
        spatialRead: any SpatialReadContract,
        cacheService: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()
    ) {
        self.spatialRead = spatialRead
        self.cacheService = cacheService
    }

    func importRouteFromCloud(_ route: Route) async throws {
        let firstWaypointCoordinate = await resolveFirstWaypointCoordinate(for: route,
                                                                           using: spatialRead)
        try Route.importFromCloud(route, firstWaypointCoordinate: firstWaypointCoordinate)
    }

    func importReferenceEntityFromCloud(markerParameters: MarkerParameters, entity: POI) async throws {
        try await RealmReferenceEntity.importFromCloud(markerParameters: markerParameters,
                                                       entity: entity,
                                                       using: spatialRead)
    }

    func removeTemporaryReferenceEntities() async throws {
        try RealmReferenceEntity.removeAllTemporary()
    }

    func removeAllReferenceEntities() async throws {
        try await RealmReferenceEntity.removeAllForCacheReset()
    }

    func removeAllRoutes() async throws {
        let routes = await spatialRead.routes()

        for route in routes {
            try Route.delete(route.id)
        }
    }

    func clearNewReferenceEntitiesAndRoutes() async throws {
        try RealmReferenceEntity.clearNew()
        try Route.clearNew()
    }

    func restoreCachedAddresses(_ addresses: [AddressCacheRecord]) async throws {
        do {
            try cacheService.storeCachedAddresses(addresses)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to restore cached addresses into GRDB: \(error)")
            throw RouteDataError.databaseError
        }
    }

    func cleanCorruptReferenceEntities() async throws {
        try await RealmReferenceEntity.cleanCorruptEntities(using: spatialRead)
    }

    private func resolveFirstWaypointCoordinate(for route: Route,
                                                using spatialRead: any SpatialReadContract) async -> CLLocationCoordinate2D? {
        await Route.firstWaypointCoordinate(for: route.waypoints, using: spatialRead)
    }
}

@MainActor
private extension MarkerParameters {
    init?(marker: ReferenceEntity, markerID: String? = nil) {
        let entity = StorageServiceRegistry.resolvedSpatialData.pointOfInterest(byKey: marker.entityKey)
            ?? GenericLocation(ref: marker)
        self.init(entity: entity,
                  markerId: markerID ?? marker.id,
                  estimatedAddress: marker.estimatedAddress,
                  nickname: marker.nickname,
                  annotation: marker.annotation,
                  lastUpdatedDate: marker.lastUpdatedDate)
    }
}

@MainActor
private func resolvedPointOfInterest(for marker: ReferenceEntity) async -> POI {
    if let entityKey = marker.entityKey,
       let pointOfInterest = await StorageServiceRegistry.pointsOfInterest.pointOfInterest(byKey: entityKey) {
        return pointOfInterest
    }

    return GenericLocation(ref: marker)
}

private func clCoordinate(from coordinate: SSGeoCoordinate) -> CLLocationCoordinate2D {
    CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude)
}

private func ssGeoCoordinate(from coordinate: CLLocationCoordinate2D) -> SSGeoCoordinate {
    SSGeoCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
}

private func clLocation(from location: SSGeoLocation) -> CLLocation {
    CLLocation(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
}

private func ssGeoLocation(from location: CLLocation) -> SSGeoLocation {
    SSGeoLocation(coordinate: ssGeoCoordinate(from: location.coordinate))
}

private func coordinatesApproximatelyEqual(
    _ lhs: CLLocationCoordinate2D,
    _ rhs: CLLocationCoordinate2D,
    threshold: CLLocationDegrees = 0.0000009
) -> Bool {
    abs(lhs.latitude - rhs.latitude) <= threshold && abs(lhs.longitude - rhs.longitude) <= threshold
}

@MainActor
private extension RoutePersistenceRequest {
    var bridgeResolvedFirstWaypointCoordinate: SSGeoCoordinate? {
        firstWaypointCoordinate ?? waypoints.ordered.first?.importedReferenceEntity?.coordinate
    }

    func bridgeRoute(id: String? = nil) -> Route {
        var route = Route(
            name: name,
            description: routeDescription,
            waypoints: waypoints,
            firstWaypointCoordinate: bridgeResolvedFirstWaypointCoordinate.map { clCoordinate(from: $0) }
        )

        if let id {
            route.id = id
        }

        return route
    }

    func bridgeApplied(to route: Route) -> Route {
        var updatedRoute = route

        if updatedRoute.name != name {
            updatedRoute.name = name
        }

        if updatedRoute.routeDescription != routeDescription {
            updatedRoute.routeDescription = routeDescription
        }

        let existingMarkerIDs = updatedRoute.waypoints.ordered.map(\.markerId)
        let updatedMarkerIDs = waypoints.ordered.map(\.markerId)
        if existingMarkerIDs != updatedMarkerIDs {
            updatedRoute.waypoints = waypoints
            updatedRoute.firstWaypointLatitude = bridgeResolvedFirstWaypointCoordinate?.latitude
            updatedRoute.firstWaypointLongitude = bridgeResolvedFirstWaypointCoordinate?.longitude
        }

        return updatedRoute
    }
}
