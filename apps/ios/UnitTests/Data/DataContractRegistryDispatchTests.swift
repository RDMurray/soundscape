//
//  DataContractRegistryDispatchTests.swift
//  UnitTests
//
//  Copyright (c) Soundscape Community Contributers.
//

import XCTest
import CoreLocation
import struct SSDataContracts.AddressCacheRecord
import struct SSDataContracts.CoordinateParameters
import struct SSDataContracts.EstimatedAddressReadData
import struct SSDataContracts.EntityParameters
import struct SSDataContracts.LocationParameters
import struct SSDataContracts.MarkerParameters
import struct SSDataContracts.ReferenceCalloutReadData
import struct SSDataContracts.ReferenceReadMetadata
import struct SSDataContracts.RouteReadMetadata
import struct SSDataContracts.RouteParameters
import struct SSDataContracts.RouteWaypointParameters
import SSDataDomain
import struct SSDataContracts.SpatialIntersectionRegion
import enum SSDataContracts.RouteDataError
import SSGeo
import SoundscapeIOSData
import struct SSDataDomain.ReferenceEntity
@testable import SoundscapeIOSRealm
@testable import Soundscape

private func makeSSGeoCoordinate(_ coordinate: CLLocationCoordinate2D) -> SSGeoCoordinate {
    SSGeoCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
}

@MainActor
private func configureSpatialData(
    spatialRead: SpatialReadContract,
    spatialWrite: SpatialWriteContract? = nil,
    spatialMaintenanceWrite: SpatialMaintenanceWriteContract? = nil,
    cachedAddressRecords: (() async -> [AddressCacheRecord])? = nil,
    restoreCachedAddresses: (([AddressCacheRecord]) async throws -> Void)? = nil
) {
    let resolvedWrite = spatialWrite ?? RealmSpatialWriteContract(spatialRead: spatialRead)
    let resolvedMaintenanceWrite = spatialMaintenanceWrite ?? RealmSpatialMaintenanceWriteContract(spatialRead: spatialRead)
    let cacheService = GRDBSpatialCacheMaintenanceService()
    let cacheReadService = GRDBSpatialCacheReadService(cacheService: cacheService)
    let estimatedAddressService = GRDBEstimatedAddressService(
        cacheReadService: cacheReadService,
        cacheService: cacheService,
        reverseGeocode: GRDBEstimatedAddressService.liveReverseGeocode
    )

    DataContractRegistry.configure(
        spatialData: CompositeSpatialDataContract(
            spatialRead: spatialRead,
            spatialWrite: resolvedWrite,
            spatialMaintenanceWrite: resolvedMaintenanceWrite
        )
    )
    let spatialGraphRead = ContractBackedSpatialGraphReadService(spatialRead: spatialRead)
    let routeStorage = ContractBackedRouteStorageService(
        spatialRead: spatialRead,
        spatialWrite: resolvedWrite,
        spatialMaintenanceWrite: resolvedMaintenanceWrite
    )
    let referenceStorage = ContractBackedReferenceStorageService(
        spatialRead: spatialRead,
        spatialWrite: resolvedWrite,
        spatialMaintenanceWrite: resolvedMaintenanceWrite,
        cachedAddressRecords: cachedAddressRecords ?? { [] },
        restoreCachedAddresses: restoreCachedAddresses ?? { _ in }
    )
    let pointOfInterestStorage = ContractBackedPointOfInterestStorageService(
        spatialRead: spatialRead,
        spatialWrite: resolvedWrite,
        estimatedAddressResolver: { location in
            await estimatedAddressService.estimatedAddress(near: location)
        },
        materializePointOfInterest: { location in
            try await PointOfInterestMaterializer.materialize(
                from: location,
                resolvePointOfInterestByKey: { key in
                    await spatialRead.poi(byKey: key)
                }
            )
        }
    )
    StorageServiceRegistry.installDefaults(
        spatialCache: StorageSpatialCache(
            backingServiceType: GRDBSpatialCacheMaintenanceService.self,
            clearCacheFiles: cacheService.clearCacheFiles,
            tileFetchStatus: cacheService.tileFetchStatus(for:),
            storeFetchedTile: cacheService.storeFetchedTile(_:parsedData:etag:superCategories:),
            trackedTiles: cacheService.trackedTiles(at:destinationCoordinate:),
            refreshCachedTile: cacheService.refreshCachedTile(_:),
            expireCachedTiles: cacheService.expireCachedTiles,
            cachedTileETag: cacheService.cachedTileETag(for:)
        ),
        resolvedSpatialData: StorageResolvedSpatialData(
            pointOfInterestByKey: { key in
                guard let key else {
                    return nil
                }
                cacheReadService.resolvedPointOfInterest(byKey: key)
            },
            intersectionsForRoadKey: { key in
                cacheReadService.resolvedIntersections(forRoadKey: key)
            },
            roadsForIntersectionKey: { key in
                cacheReadService.resolvedRoads(forIntersectionKey: key)
            }
        ),
        spatialGraphRead: spatialGraphRead.storageSpatialGraph(),
        routeStorage: routeStorage.storageRoutes(reversedRouteFactory: { route in
            try await Route.createReversedRoute(
                from: route,
                using: spatialRead,
                spatialWrite: resolvedWrite
            )
        }),
        referenceStorage: referenceStorage.storageReferences(),
        pointOfInterestStorage: pointOfInterestStorage.storagePointsOfInterest()
    )
}

@MainActor
final class DataContractRegistryDispatchTests: XCTestCase {
    override func setUp() {
        super.setUp()
        DataContractRegistry.configureWithRealmDefaults()
    }

    private final class MockSpatialReadContract: SpatialReadContract {
        var routesToReturn: [Route] = []
        var routesByKey: [String: Route] = [:]
        var routeMetadataByKey: [String: SSDataContracts.RouteReadMetadata] = [:]
        var routeParametersByLookupKey: [String: RouteParameters] = [:]
        var routeParametersToReturn: [RouteParameters] = []
        var routesContainingByMarkerID: [String: [Route]] = [:]
        var referenceByID: [String: RealmReferenceEntity] = [:]
        var referenceCalloutByID: [String: SSDataContracts.ReferenceCalloutReadData] = [:]
        var distanceToClosestLocationByMarkerID: [String: Double] = [:]
        var referenceMetadataByID: [String: SSDataContracts.ReferenceReadMetadata] = [:]
        var markerParametersByID: [String: MarkerParameters] = [:]
        var markerParametersByCoordinate: [String: MarkerParameters] = [:]
        var referenceMetadataByEntityKey: [String: SSDataContracts.ReferenceReadMetadata] = [:]
        var markerParametersByEntityKey: [String: MarkerParameters] = [:]
        var markerParametersToReturn: [MarkerParameters] = []
        var referenceByEntityKey: [String: RealmReferenceEntity] = [:]
        var pointsOfInterestByKey: [String: POI] = [:]
        var roadsByKey: [String: Road] = [:]
        var roadTypesByKey: [String: String] = [:]
        var roadRoundaboutsByKey: [String: Bool] = [:]
        var roadCoordinatesByKey: [String: [SSGeoCoordinate]] = [:]
        var intersectionsByRoadKey: [String: [SoundscapeIOSData.Intersection]] = [:]
        var roadsByIntersectionKey: [String: [Road]] = [:]
        var tileSnapshotsValue: [SpatialDataTileSnapshot] = []
        var referenceEntitiesNearByCoordinate: [String: [ReferenceEntity]] = [:]
        var genericLocationsByCoordinate: [String: [POI]] = [:]

        private(set) var routeByKeyCalls: [String] = []
        private(set) var routeMetadataByKeyCalls: [String] = []
        private(set) var routeParametersByKeyCalls: [String] = []
        private(set) var routeParametersForBackupCalls = 0
        private(set) var routesContainingCalls: [String] = []
        private(set) var referenceByIDCalls: [String] = []
        private(set) var referenceCalloutByIDCalls: [String] = []
        private(set) var distanceToClosestLocationCalls: [String] = []
        private(set) var referenceMetadataByIDCalls: [String] = []
        private(set) var markerParametersByIDCalls: [String] = []
        private(set) var markerParametersByCoordinateCalls: [String] = []
        private(set) var referenceMetadataByEntityKeyCalls: [String] = []
        private(set) var markerParametersByEntityKeyCalls: [String] = []
        private(set) var markerParametersForBackupCalls = 0
        private(set) var referenceByEntityKeyCalls: [String] = []
        private(set) var poiByKeyCalls: [String] = []
        private(set) var referenceEntitiesNearCalls: [String] = []
        private(set) var roadByKeyCalls: [String] = []
        private(set) var roadTypeByKeyCalls: [String] = []
        private(set) var roadIsRoundaboutByKeyCalls: [String] = []
        private(set) var roadCoordinatesByKeyCalls: [String] = []
        private(set) var intersectionsByRoadKeyCalls: [String] = []
        private(set) var roadsByIntersectionKeyCalls: [String] = []
        private(set) var tileSnapshotsAroundCalls: [(location: SSGeoLocation, radiusMeters: Double, zoomLevel: UInt)] = []
        private(set) var genericLocationsNearCalls: [String] = []

        func routes() async -> [Route] {
            routesToReturn
        }

        func route(byKey key: String) async -> Route? {
            routeByKeyCalls.append(key)
            return routesByKey[key]
        }

        func routeMetadata(byKey key: String) async -> SSDataContracts.RouteReadMetadata? {
            routeMetadataByKeyCalls.append(key)
            return routeMetadataByKey[key]
        }

        func routeParameters(byKey key: String, context: RouteParameters.Context) async -> RouteParameters? {
            let lookupKey = "\(key)|\(contextKey(context))"
            routeParametersByKeyCalls.append(lookupKey)
            return routeParametersByLookupKey[lookupKey]
        }

        func routeParametersForBackup() async -> [RouteParameters] {
            routeParametersForBackupCalls += 1
            return routeParametersToReturn
        }

        func routes(containingMarkerID markerID: String) async -> [Route] {
            routesContainingCalls.append(markerID)
            return routesContainingByMarkerID[markerID] ?? []
        }

        func referenceEntity(byID id: String) async -> ReferenceEntity? {
            referenceByIDCalls.append(id)
            return referenceByID[id]?.domainEntity
        }

        func referenceCallout(byID id: String) async -> SSDataContracts.ReferenceCalloutReadData? {
            referenceCalloutByIDCalls.append(id)
            return referenceCalloutByID[id]
        }

        func distanceToClosestLocation(forMarkerID id: String, from location: SSGeoLocation) async -> Double? {
            distanceToClosestLocationCalls.append(id)
            return distanceToClosestLocationByMarkerID[id]
        }

        func referenceMetadata(byID id: String) async -> SSDataContracts.ReferenceReadMetadata? {
            referenceMetadataByIDCalls.append(id)
            return referenceMetadataByID[id]
        }

        func referenceMetadata(byEntityKey key: String) async -> SSDataContracts.ReferenceReadMetadata? {
            referenceMetadataByEntityKeyCalls.append(key)
            return referenceMetadataByEntityKey[key]
        }

        func markerParameters(byID id: String) async -> MarkerParameters? {
            markerParametersByIDCalls.append(id)
            return markerParametersByID[id]
        }

        func markerParameters(byCoordinate coordinate: SSGeoCoordinate) async -> MarkerParameters? {
            let key = coordinateKey(coordinate)
            markerParametersByCoordinateCalls.append(key)
            return markerParametersByCoordinate[key]
        }

        func markerParameters(byEntityKey key: String) async -> MarkerParameters? {
            markerParametersByEntityKeyCalls.append(key)
            return markerParametersByEntityKey[key]
        }

        func markerParametersForBackup() async -> [MarkerParameters] {
            markerParametersForBackupCalls += 1
            return markerParametersToReturn
        }

        func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? {
            referenceByEntityKeyCalls.append(key)
            return referenceByEntityKey[key]?.domainEntity
        }

        func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? {
            nil
        }

        func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? {
            nil
        }

        func referenceEntities() async -> [ReferenceEntity] {
            []
        }

        func cachedAddressRecords() async -> [SSDataContracts.AddressCacheRecord] {
            []
        }

        func recentlySelectedPOIs() async -> [POI] {
            []
        }

        func estimatedAddress(near location: SSGeoLocation) async -> SSDataContracts.EstimatedAddressReadData? {
            nil
        }

        func referenceEntities(near coordinate: SSGeoCoordinate, rangeMeters: Double) async -> [ReferenceEntity] {
            let key = coordinateKey(coordinate)
            referenceEntitiesNearCalls.append(key)
            return referenceEntitiesNearByCoordinate[key] ?? []
        }

        func poi(byKey key: String) async -> POI? {
            poiByKeyCalls.append(key)
            return pointsOfInterestByKey[key]
        }

        func syncPointOfInterest(byKey key: String?) -> POI? {
            guard let key else {
                return nil
            }

            poiByKeyCalls.append(key)
            return pointsOfInterestByKey[key]
        }

        func road(byKey key: String) async -> Road? {
            roadByKeyCalls.append(key)
            return roadsByKey[key]
        }

        func syncRoadType(forKey key: String) -> String? {
            roadTypeByKeyCalls.append(key)
            return roadTypesByKey[key]
        }

        func roadType(forKey key: String) async -> String? {
            roadTypeByKeyCalls.append(key)
            return roadTypesByKey[key]
        }

        func syncRoadIsRoundabout(forKey key: String) -> Bool {
            roadIsRoundaboutByKeyCalls.append(key)
            return roadRoundaboutsByKey[key] ?? false
        }

        func roadIsRoundabout(forKey key: String) async -> Bool {
            roadIsRoundaboutByKeyCalls.append(key)
            return roadRoundaboutsByKey[key] ?? false
        }

        func syncRoadCoordinates(forKey key: String) -> [CLLocationCoordinate2D]? {
            roadCoordinatesByKeyCalls.append(key)
            return roadCoordinatesByKey[key]?.map {
                CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
            }
        }

        func roadCoordinates(forKey key: String) async -> [SSGeoCoordinate]? {
            roadCoordinatesByKeyCalls.append(key)
            return roadCoordinatesByKey[key]
        }

        func syncIntersections(forRoadKey key: String) -> [SoundscapeIOSData.Intersection] {
            intersectionsByRoadKeyCalls.append(key)
            return intersectionsByRoadKey[key] ?? []
        }

        func intersections(forRoadKey key: String) async -> [SoundscapeIOSData.Intersection] {
            intersectionsByRoadKeyCalls.append(key)
            return intersectionsByRoadKey[key] ?? []
        }

        func syncRoads(forIntersectionKey key: String) -> [Road] {
            roadsByIntersectionKeyCalls.append(key)
            return roadsByIntersectionKey[key] ?? []
        }

        func roads(forIntersectionKey key: String) async -> [Road] {
            roadsByIntersectionKeyCalls.append(key)
            return roadsByIntersectionKey[key] ?? []
        }

        func syncMarkersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity] {
            let key = coordinateKey(SSGeoCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude))
            referenceEntitiesNearCalls.append(key)
            return referenceEntitiesNearByCoordinate[key] ?? []
        }

        func syncTileSnapshots(around location: CLLocation,
                               radius: CLLocationDistance,
                               zoomLevel: UInt) -> [SpatialDataTileSnapshot] {
            let ssGeoLocation = SSGeoLocation(
                coordinate: SSGeoCoordinate(latitude: location.coordinate.latitude,
                                            longitude: location.coordinate.longitude)
            )
            tileSnapshotsAroundCalls.append((ssGeoLocation, radius, zoomLevel))
            return tileSnapshotsValue
        }

        func tileSnapshots(around location: SSGeoLocation, radiusMeters: Double, zoomLevel: UInt) async -> [SpatialDataTileSnapshot] {
            tileSnapshotsAroundCalls.append((location, radiusMeters, zoomLevel))
            return tileSnapshotsValue
        }

        func syncGenericLocations(near location: CLLocation, range: CLLocationDistance?) -> [POI] {
            let key = coordinateKey(SSGeoCoordinate(latitude: location.coordinate.latitude,
                                                    longitude: location.coordinate.longitude))
            genericLocationsNearCalls.append(key)
            return genericLocationsByCoordinate[key] ?? []
        }

        func tiles(forDestinations: Bool, forReferences: Bool, at zoomLevel: UInt, destination: ReferenceEntity?) async -> Set<VectorTile> {
            []
        }

        func genericLocations(near location: SSGeoLocation, rangeMeters: Double?) async -> [POI] {
            let key = coordinateKey(location.coordinate)
            genericLocationsNearCalls.append(key)
            return genericLocationsByCoordinate[key] ?? []
        }

        private func contextKey(_ context: RouteParameters.Context) -> String {
            switch context {
            case .backup:
                return "backup"
            case .share:
                return "share"
            }
        }

        private func coordinateKey(_ coordinate: SSGeoCoordinate) -> String {
            "\(coordinate.latitude),\(coordinate.longitude)"
        }
    }

    private final class MockSpatialWriteContract: SpatialWriteContract {
        var markerIDsByEntityKey: [String: String] = [:]
        var nextTemporaryID = "temp-marker-id"
        private(set) var addRouteCalls: [String] = []
        private(set) var markRouteSelectedCalls: [String] = []
        private(set) var deleteRouteCalls: [String] = []
        private(set) var updateRouteCalls: [String] = []
        private(set) var addReferenceEntityByEntityKeyCalls: [String] = []
        private(set) var addReferenceEntityByLocationCalls: [String] = []
        private(set) var addTemporaryReferenceEntityByEntityKeyCalls: [String] = []
        private(set) var addTemporaryReferenceEntityByLocationCalls: [String] = []
        private(set) var updateReferenceEntityCalls: [String] = []
        private(set) var markReferenceEntitySelectedCalls: [String] = []
        private(set) var setReferenceEntityTemporaryCalls: [(id: String, temporary: Bool)] = []
        private(set) var markPointOfInterestSelectedCalls: [String] = []
        private(set) var removeReferenceEntityCalls: [String] = []

        func addRoute(_ route: Route) async throws {
            addRouteCalls.append(route.id)
        }

        func markRouteSelected(id: String) async throws {
            markRouteSelectedCalls.append(id)
        }

        func deleteRoute(id: String) async throws {
            deleteRouteCalls.append(id)
        }

        func updateRoute(_ route: Route) async throws {
            updateRouteCalls.append(route.id)
        }

        func addReferenceEntity(entityKey: String, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
            addReferenceEntityByEntityKeyCalls.append(entityKey)
            return markerIDsByEntityKey[entityKey] ?? nextTemporaryID
        }

        func addReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
            let coordinate = location.location.coordinate
            addReferenceEntityByLocationCalls.append("\(coordinate.latitude),\(coordinate.longitude)")
            return nextTemporaryID
        }

        func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String {
            addTemporaryReferenceEntityByEntityKeyCalls.append(entityKey)
            return markerIDsByEntityKey[entityKey] ?? nextTemporaryID
        }

        func addTemporaryReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?) async throws -> String {
            let coordinate = location.location.coordinate
            addTemporaryReferenceEntityByLocationCalls.append("\(coordinate.latitude),\(coordinate.longitude)")
            return nextTemporaryID
        }

        func updateReferenceEntity(id: String, location: SSGeoCoordinate?, nickname: String?, estimatedAddress: String?, annotation: String?) async throws {
            updateReferenceEntityCalls.append(id)
        }

        func markReferenceEntitySelected(id: String) async throws {
            markReferenceEntitySelectedCalls.append(id)
        }

        func setReferenceEntityTemporary(id: String, temporary: Bool) async throws {
            setReferenceEntityTemporaryCalls.append((id, temporary))
        }

        func markPointOfInterestSelected(entityKey: String) async throws {
            markPointOfInterestSelectedCalls.append(entityKey)
        }

        func removeReferenceEntity(id: String) async throws {
            removeReferenceEntityCalls.append(id)
        }
    }

    private final class MockSpatialMaintenanceWriteContract: SpatialMaintenanceWriteContract {
        private(set) var importRouteFromCloudCalls: [String] = []
        private(set) var importReferenceEntityFromCloudCalls: [String?] = []
        private(set) var removeTemporaryReferenceEntitiesCalls = 0
        private(set) var removeAllReferenceEntitiesCalls = 0
        private(set) var removeAllRoutesCalls = 0
        private(set) var clearNewReferenceEntitiesAndRoutesCalls = 0
        private(set) var restoreCachedAddressCounts: [Int] = []
        private(set) var cleanCorruptReferenceEntitiesCalls = 0

        func importRouteFromCloud(_ route: Route) async throws {
            importRouteFromCloudCalls.append(route.id)
        }

        func importReferenceEntityFromCloud(markerParameters: MarkerParameters, entity: POI) async throws {
            importReferenceEntityFromCloudCalls.append(markerParameters.id)
        }

        func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
            GenericLocation(lat: location.coordinate.latitude,
                            lon: location.coordinate.longitude,
                            name: location.name)
        }

        func removeTemporaryReferenceEntities() async throws {
            removeTemporaryReferenceEntitiesCalls += 1
        }

        func removeAllReferenceEntities() async throws {
            removeAllReferenceEntitiesCalls += 1
        }

        func removeAllRoutes() async throws {
            removeAllRoutesCalls += 1
        }

        func clearNewReferenceEntitiesAndRoutes() async throws {
            clearNewReferenceEntitiesAndRoutesCalls += 1
        }

        func restoreCachedAddresses(_ addresses: [SSDataContracts.AddressCacheRecord]) async throws {
            restoreCachedAddressCounts.append(addresses.count)
        }

        func cleanCorruptReferenceEntities() async throws {
            cleanCorruptReferenceEntitiesCalls += 1
        }
    }

    override func tearDown() {
        StorageServiceRegistry.resetForTesting()
        DataContractRegistry.resetForTesting()
        super.tearDown()
    }

    func testSpatialReadDispatchesToConfiguredContract() async {
        let mock = MockSpatialReadContract()
        var route = Route()
        route.id = "route-1"
        mock.routesToReturn = [route]
        mock.routesByKey[route.id] = route
        mock.routeMetadataByKey[route.id] = SSDataContracts.RouteReadMetadata(id: route.id, lastUpdatedDate: route.lastUpdatedDate)
        mock.routeParametersByLookupKey["\(route.id)|backup"] = RouteParameters(id: route.id,
                                                                                name: "Route 1",
                                                                                routeDescription: nil,
                                                                                waypoints: [],
                                                                                createdDate: nil,
                                                                                lastUpdatedDate: route.lastUpdatedDate,
                                                                                lastSelectedDate: nil)
        mock.routeParametersToReturn = [RouteParameters(id: route.id,
                                                       name: "Route 1",
                                                       routeDescription: nil,
                                                       waypoints: [],
                                                       createdDate: nil,
                                                       lastUpdatedDate: route.lastUpdatedDate,
                                                       lastSelectedDate: nil)]
        mock.routesContainingByMarkerID["marker-1"] = [route]

        let reference = RealmReferenceEntity(coordinate: CLLocationCoordinate2D(latitude: 47.62, longitude: -122.35))
        reference.id = "marker-1"
        mock.referenceByID[reference.id] = reference
        mock.referenceCalloutByID[reference.id] = SSDataContracts.ReferenceCalloutReadData(name: "Marker 1", superCategory: "undefined")
        mock.distanceToClosestLocationByMarkerID[reference.id] = 12.34
        mock.referenceMetadataByID[reference.id] = SSDataContracts.ReferenceReadMetadata(id: reference.id, lastUpdatedDate: reference.lastUpdatedDate)
        mock.markerParametersByID[reference.id] = MarkerParameters(name: "Marker 1", latitude: 47.62, longitude: -122.35)
        mock.markerParametersByCoordinate["47.62,-122.35"] = MarkerParameters(name: "Marker by Coordinate", latitude: 47.62, longitude: -122.35)
        mock.referenceMetadataByEntityKey["entity-1"] = SSDataContracts.ReferenceReadMetadata(id: reference.id, lastUpdatedDate: reference.lastUpdatedDate)
        mock.markerParametersByEntityKey["entity-1"] = MarkerParameters(name: "Marker Entity Key 1", latitude: 47.62, longitude: -122.35)
        mock.markerParametersToReturn = [MarkerParameters(name: "Marker 1", latitude: 47.62, longitude: -122.35)]
        mock.referenceByEntityKey["entity-1"] = reference

        configureSpatialData(spatialRead: mock)

        let fetchedRoutes = await DataContractRegistry.spatialData.routes()
        let fetchedRoute = await DataContractRegistry.spatialData.route(byKey: route.id)
        let fetchedRouteMetadata = await DataContractRegistry.spatialData.routeMetadata(byKey: route.id)
        let fetchedRouteParameter = await DataContractRegistry.spatialData.routeParameters(byKey: route.id, context: .backup)
        let fetchedRouteParameters = await DataContractRegistry.spatialData.routeParametersForBackup()
        let routesContainingMarker = await DataContractRegistry.spatialData.routes(containingMarkerID: "marker-1")
        let fetchedReferenceByID = await DataContractRegistry.spatialData.referenceEntity(byID: "marker-1")
        let fetchedReferenceCallout = await DataContractRegistry.spatialData.referenceCallout(byID: "marker-1")
        let markerLocation = SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 47.62, longitude: -122.35))
        let fetchedDistance = await DataContractRegistry.spatialData.distanceToClosestLocation(forMarkerID: "marker-1",
                                                                                               from: markerLocation)
        let fetchedReferenceMetadata = await DataContractRegistry.spatialData.referenceMetadata(byID: "marker-1")
        _ = await DataContractRegistry.spatialData.markerParameters(byID: "marker-1")
        let fetchedMarkerParametersByCoordinate = await DataContractRegistry.spatialData.markerParameters(byCoordinate: SSGeoCoordinate(latitude: 47.62,
                                                                                                                         longitude: -122.35))
        let fetchedReferenceMetadataByEntityKey = await DataContractRegistry.spatialData.referenceMetadata(byEntityKey: "entity-1")
        let fetchedMarkerParametersByEntityKey = await DataContractRegistry.spatialData.markerParameters(byEntityKey: "entity-1")
        let fetchedMarkerParameters = await DataContractRegistry.spatialData.markerParametersForBackup()
        let fetchedReferenceByEntityKey = await DataContractRegistry.spatialData.referenceEntity(byEntityKey: "entity-1")

        XCTAssertEqual(fetchedRoutes.count, 1)
        XCTAssertEqual(fetchedRoute?.id, route.id)
        XCTAssertEqual(fetchedRouteMetadata?.id, route.id)
        XCTAssertEqual(fetchedRouteParameter?.id, route.id)
        XCTAssertEqual(fetchedRouteParameters.count, 1)
        XCTAssertEqual(routesContainingMarker.count, 1)
        XCTAssertEqual(fetchedReferenceByID?.id, reference.id)
        XCTAssertEqual(fetchedReferenceCallout?.name, "Marker 1")
        XCTAssertEqual(fetchedDistance ?? -1, 12.34, accuracy: 0.0001)
        XCTAssertEqual(fetchedMarkerParametersByCoordinate?.location.coordinate.latitude ?? -1, 47.62, accuracy: 0.0001)
        XCTAssertEqual(fetchedMarkerParametersByCoordinate?.location.coordinate.longitude ?? -1, -122.35, accuracy: 0.0001)
        XCTAssertEqual(fetchedReferenceMetadata?.id, reference.id)
        XCTAssertEqual(fetchedReferenceMetadataByEntityKey?.id, reference.id)
        XCTAssertNotNil(fetchedMarkerParametersByEntityKey)
        XCTAssertEqual(fetchedMarkerParameters.count, 1)
        XCTAssertEqual(fetchedReferenceByEntityKey?.id, reference.id)

        XCTAssertEqual(mock.routeByKeyCalls, [route.id])
        XCTAssertEqual(mock.routeMetadataByKeyCalls, [route.id])
        XCTAssertEqual(mock.routeParametersByKeyCalls, ["\(route.id)|backup"])
        XCTAssertEqual(mock.routeParametersForBackupCalls, 1)
        XCTAssertEqual(mock.routesContainingCalls, ["marker-1"])
        XCTAssertEqual(mock.referenceByIDCalls, ["marker-1"])
        XCTAssertEqual(mock.referenceCalloutByIDCalls, ["marker-1"])
        XCTAssertEqual(mock.distanceToClosestLocationCalls, ["marker-1"])
        XCTAssertEqual(mock.referenceMetadataByIDCalls, ["marker-1"])
        XCTAssertEqual(mock.markerParametersByIDCalls, ["marker-1"])
        XCTAssertEqual(mock.markerParametersByCoordinateCalls, ["47.62,-122.35"])
        XCTAssertEqual(mock.referenceMetadataByEntityKeyCalls, ["entity-1"])
        XCTAssertEqual(mock.markerParametersByEntityKeyCalls, ["entity-1"])
        XCTAssertEqual(mock.markerParametersForBackupCalls, 1)
        XCTAssertEqual(mock.referenceByEntityKeyCalls, ["entity-1"])
    }

    func testResetForTestingRestoresDefaultRealmAdapter() async {
        let mock = MockSpatialReadContract()
        var route = Route()
        route.id = "configured-route"
        mock.routesByKey[route.id] = route
        configureSpatialData(spatialRead: mock)

        let configuredRoute = await DataContractRegistry.spatialData.route(byKey: route.id)

        XCTAssertEqual(configuredRoute?.id, route.id)
        XCTAssertEqual(mock.routeByKeyCalls, [route.id])
        XCTAssertTrue(DataContractRegistry.spatialData is CompositeSpatialDataContract)

        DataContractRegistry.resetForTesting()

        _ = await DataContractRegistry.spatialData.route(byKey: route.id)

        XCTAssertTrue(DataContractRegistry.spatialData is CompositeSpatialDataContract)
        XCTAssertEqual(mock.routeByKeyCalls, [route.id])
    }

    func testSpatialGraphReadDispatchesToConfiguredContract() async throws {
        let mock = MockSpatialReadContract()
        let road = MockRoad(key: "road-1",
                            localizedName: "Pine Street",
                            superCategory: "roads",
                            coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493))
        let intersection = SoundscapeIOSData.Intersection.synthesized(
            key: "intersection-1",
            coordinate: CLLocationCoordinate2D(latitude: 47.6206, longitude: -122.3494),
            roadIDs: ["road-1"]
        )
        let tileLocation = SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493))
        mock.roadsByKey["road-1"] = road
        mock.roadTypesByKey["road-1"] = "road"
        mock.roadRoundaboutsByKey["road-1"] = true
        mock.roadCoordinatesByKey["road-1"] = [SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493)]
        mock.intersectionsByRoadKey["road-1"] = [intersection]
        mock.roadsByIntersectionKey["intersection-1"] = [road]
        mock.tileSnapshotsValue = [
            SpatialDataTileSnapshot(tile: VectorTile(tileX: 0, tileY: 0, zoom: 16),
                                    pointsOfInterest: [],
                                    intersections: [intersection],
                                    roads: [road])
        ]
        configureSpatialData(spatialRead: mock)

        let fetchedRoad = await DataContractRegistry.spatialData.road(byKey: "road-1")
        let fetchedRoadType = await DataContractRegistry.spatialData.roadType(forKey: "road-1")
        let fetchedRoundabout = await DataContractRegistry.spatialData.roadIsRoundabout(forKey: "road-1")
        let fetchedRoadCoordinates = await DataContractRegistry.spatialData.roadCoordinates(forKey: "road-1")
        let fetchedIntersections = await DataContractRegistry.spatialData.intersections(forRoadKey: "road-1")
        let fetchedRoads = await DataContractRegistry.spatialData.roads(forIntersectionKey: "intersection-1")
        let fetchedTileSnapshots = await DataContractRegistry.spatialData.tileSnapshots(around: tileLocation,
                                                                                        radiusMeters: 50,
                                                                                        zoomLevel: 16)

        XCTAssertEqual(fetchedRoad?.key, "road-1")
        XCTAssertEqual(fetchedRoadType, "road")
        XCTAssertTrue(fetchedRoundabout)
        XCTAssertEqual(fetchedRoadCoordinates?.map(\.latitude), [47.6205])
        XCTAssertEqual(fetchedIntersections.map(\.key), ["intersection-1"])
        XCTAssertEqual(fetchedRoads.map(\.key), ["road-1"])
        XCTAssertEqual(fetchedTileSnapshots.first?.intersections.map(\.key), ["intersection-1"])

        XCTAssertEqual(mock.roadByKeyCalls, ["road-1"])
        XCTAssertEqual(mock.roadTypeByKeyCalls, ["road-1"])
        XCTAssertEqual(mock.roadIsRoundaboutByKeyCalls, ["road-1"])
        XCTAssertEqual(mock.roadCoordinatesByKeyCalls, ["road-1"])
        XCTAssertEqual(mock.intersectionsByRoadKeyCalls, ["road-1"])
        XCTAssertEqual(mock.roadsByIntersectionKeyCalls, ["intersection-1"])
        XCTAssertEqual(mock.tileSnapshotsAroundCalls.count, 1)
        let tileSnapshotsCall = try XCTUnwrap(mock.tileSnapshotsAroundCalls.first)
        XCTAssertEqual(tileSnapshotsCall.radiusMeters, 50, accuracy: 0.0001)
        XCTAssertEqual(tileSnapshotsCall.zoomLevel, 16)
        XCTAssertEqual(tileSnapshotsCall.location.coordinate.latitude, 47.6205, accuracy: 0.0001)
        XCTAssertEqual(tileSnapshotsCall.location.coordinate.longitude, -122.3493, accuracy: 0.0001)
    }

    func testStorageServiceRegistrySpatialGraphReadUsesConfiguredContractReads() async {
        let mock = MockSpatialReadContract()
        let pointOfInterest = GenericLocation(lat: 47.6205, lon: -122.3493, name: "Space Needle")
        let road = MockRoad(key: "road-1",
                            localizedName: "Pine Street",
                            superCategory: "roads",
                            coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493))
        let intersection = SoundscapeIOSData.Intersection.synthesized(
            key: "intersection-1",
            coordinate: CLLocationCoordinate2D(latitude: 47.6206, longitude: -122.3494),
            roadIDs: ["road-1"]
        )
        let marker = ReferenceEntity(id: "marker-1",
                                     entityKey: nil,
                                     lastUpdatedDate: nil,
                                     lastSelectedDate: nil,
                                     isNew: false,
                                     isTemp: false,
                                     coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493),
                                     nickname: "Marker",
                                     estimatedAddress: nil,
                                     annotation: nil)
        mock.pointsOfInterestByKey["poi-1"] = pointOfInterest
        mock.roadsByKey["road-1"] = road
        mock.roadTypesByKey["road-1"] = "road"
        mock.roadRoundaboutsByKey["road-1"] = true
        mock.roadCoordinatesByKey["road-1"] = [SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493)]
        mock.intersectionsByRoadKey["road-1"] = [intersection]
        mock.roadsByIntersectionKey["intersection-1"] = [road]
        mock.tileSnapshotsValue = [
            SpatialDataTileSnapshot(tile: VectorTile(tileX: 0, tileY: 0, zoom: 16),
                                    pointsOfInterest: [pointOfInterest],
                                    intersections: [intersection],
                                    roads: [road])
        ]
        mock.referenceEntitiesNearByCoordinate["47.6205,-122.3493"] = [marker]
        mock.genericLocationsByCoordinate["47.6205,-122.3493"] = [pointOfInterest]
        configureSpatialData(spatialRead: mock)

        let graph = StorageServiceRegistry.spatialGraphRead
        let fetchedPOI = await graph.pointOfInterest(byKey: "poi-1")
        let fetchedRoad = await graph.road(byKey: "road-1")
        let fetchedRoadType = await graph.roadType(forKey: "road-1")
        let fetchedRoundabout = await graph.roadIsRoundabout(forKey: "road-1")
        let fetchedRoadCoordinates = await graph.roadCoordinates(forKey: "road-1")
        let fetchedIntersections = await graph.intersections(forRoadKey: "road-1")
        let fetchedRoads = await graph.roads(forIntersectionKey: "intersection-1")
        let fetchedMarkers = await graph.markersNear(CLLocationCoordinate2D(latitude: 47.6205, longitude: -122.3493),
                                                     range: 25)
        let fetchedTileSnapshots = await graph.tileSnapshots(around: CLLocation(latitude: 47.6205, longitude: -122.3493),
                                                             radius: 50,
                                                             zoomLevel: 16)
        let fetchedGenericLocations = await graph.genericLocations(near: CLLocation(latitude: 47.6205, longitude: -122.3493),
                                                                   range: 25)

        XCTAssertEqual((fetchedPOI as? GenericLocation)?.name, "Space Needle")
        XCTAssertEqual(fetchedRoad?.key, "road-1")
        XCTAssertEqual(fetchedRoadType, "road")
        XCTAssertTrue(fetchedRoundabout)
        XCTAssertEqual(fetchedRoadCoordinates?.map(\.latitude), [47.6205])
        XCTAssertEqual(fetchedIntersections.map(\.key), ["intersection-1"])
        XCTAssertEqual(fetchedRoads.map(\.key), ["road-1"])
        XCTAssertEqual(fetchedMarkers.map(\.id), ["marker-1"])
        XCTAssertEqual(fetchedTileSnapshots.first?.intersections.map(\.key), ["intersection-1"])
        XCTAssertEqual((fetchedGenericLocations.first as? GenericLocation)?.name, "Space Needle")
        XCTAssertEqual(mock.poiByKeyCalls, ["poi-1"])
        XCTAssertEqual(mock.roadByKeyCalls, ["road-1"])
        XCTAssertEqual(mock.roadTypeByKeyCalls, ["road-1"])
        XCTAssertEqual(mock.roadIsRoundaboutByKeyCalls, ["road-1"])
        XCTAssertEqual(mock.roadCoordinatesByKeyCalls, ["road-1"])
        XCTAssertEqual(mock.intersectionsByRoadKeyCalls, ["road-1"])
        XCTAssertEqual(mock.roadsByIntersectionKeyCalls, ["intersection-1"])
        XCTAssertEqual(mock.referenceEntitiesNearCalls, ["47.6205,-122.3493"])
        XCTAssertEqual(mock.genericLocationsNearCalls, ["47.6205,-122.3493"])
        XCTAssertEqual(mock.tileSnapshotsAroundCalls.count, 1)
    }

    func testStorageServiceRegistryUsesConfiguredContractBackedDefaultServices() async {
        let mock = MockSpatialReadContract()
        var route = Route()
        route.id = "route-1"
        route.name = "Route 1"

        let reference = RealmReferenceEntity(coordinate: CLLocationCoordinate2D(latitude: 47.6205, longitude: -122.3493))
        reference.id = "marker-1"

        let pointOfInterest = GenericLocation(lat: 47.6205, lon: -122.3493, name: "Space Needle")

        mock.routesByKey[route.id] = route
        mock.referenceByID[reference.id] = reference
        mock.pointsOfInterestByKey["poi-1"] = pointOfInterest

        configureSpatialData(spatialRead: mock)

        let fetchedRoute = await StorageServiceRegistry.routes.route(byID: route.id)
        let fetchedReference = await StorageServiceRegistry.references.referenceEntity(byID: reference.id)
        let fetchedPOI = await StorageServiceRegistry.pointsOfInterest.pointOfInterest(byKey: "poi-1")

        XCTAssertEqual(fetchedRoute?.id, route.id)
        XCTAssertEqual(fetchedReference?.id, reference.id)
        XCTAssertEqual((fetchedPOI as? GenericLocation)?.name, "Space Needle")
        XCTAssertEqual(mock.routeByKeyCalls, [route.id])
        XCTAssertEqual(mock.referenceByIDCalls, [reference.id])
        XCTAssertEqual(mock.poiByKeyCalls, ["poi-1"])
    }

    func testRealmDefaultsInstallConcreteStorageRegistryEntryPoints() {
        DataContractRegistry.configureWithRealmDefaults()

        XCTAssertTrue(StorageServiceRegistry.routes.backingServiceType == GRDBRouteStorageService.self)
        XCTAssertTrue(StorageServiceRegistry.references.backingServiceType == GRDBReferenceStorageService.self)
        XCTAssertTrue(StorageServiceRegistry.spatialGraphRead.backingServiceType == GRDBSpatialGraphReadService.self)
        XCTAssertTrue(StorageServiceRegistry.pointsOfInterest.backingServiceType == GRDBPointOfInterestStorageService.self)
    }

    func testSpatialDataDispatchesToConfiguredUnifiedContract() async throws {
        let readMock = MockSpatialReadContract()
        let writeMock = MockSpatialWriteContract()
        let maintenanceMock = MockSpatialMaintenanceWriteContract()
        var route = Route()
        route.id = "route-unified-1"
        readMock.routesByKey[route.id] = route

        let spatialData = CompositeSpatialDataContract(spatialRead: readMock,
                                                       spatialWrite: writeMock,
                                                       spatialMaintenanceWrite: maintenanceMock)
        DataContractRegistry.configure(spatialData: spatialData)

        let fetchedRoute = await DataContractRegistry.spatialData.route(byKey: route.id)
        try await DataContractRegistry.spatialData.addRoute(route)
        try await DataContractRegistry.spatialData.importRouteFromCloud(route)

        XCTAssertEqual(fetchedRoute?.id, route.id)
        XCTAssertEqual(readMock.routeByKeyCalls, [route.id])
        XCTAssertEqual(writeMock.addRouteCalls, [route.id])
        XCTAssertEqual(maintenanceMock.importRouteFromCloudCalls, [route.id])
        XCTAssertTrue(DataContractRegistry.spatialData is CompositeSpatialDataContract)
    }

    func testNilPropagationForMissingEntities() async {
        let mock = MockSpatialReadContract()
        configureSpatialData(spatialRead: mock)

        let route = await DataContractRegistry.spatialData.route(byKey: "missing-route")
        let routeMetadata = await DataContractRegistry.spatialData.routeMetadata(byKey: "missing-route")
        let routeParameter = await DataContractRegistry.spatialData.routeParameters(byKey: "missing-route", context: .backup)
        let reference = await DataContractRegistry.spatialData.referenceEntity(byID: "missing-marker")
        let referenceCallout = await DataContractRegistry.spatialData.referenceCallout(byID: "missing-marker")
        let unknownMarkerLocation = SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 0, longitude: 0))
        let distance = await DataContractRegistry.spatialData.distanceToClosestLocation(forMarkerID: "missing-marker",
                                                                                       from: unknownMarkerLocation)
        let referenceMetadata = await DataContractRegistry.spatialData.referenceMetadata(byID: "missing-marker")
        let markerParameters = await DataContractRegistry.spatialData.markerParameters(byID: "missing-marker")
        let markerParametersByCoordinate = await DataContractRegistry.spatialData.markerParameters(byCoordinate: SSGeoCoordinate(latitude: 47.62,
                                                                                                                longitude: -122.35))
        let referenceMetadataByEntityKey = await DataContractRegistry.spatialData.referenceMetadata(byEntityKey: "missing-entity-key")
        let markerParametersByEntityKey = await DataContractRegistry.spatialData.markerParameters(byEntityKey: "missing-entity-key")

        XCTAssertNil(route)
        XCTAssertNil(routeMetadata)
        XCTAssertNil(routeParameter)
        XCTAssertNil(reference)
        XCTAssertNil(referenceCallout)
        XCTAssertNil(distance)
        XCTAssertNil(referenceMetadata)
        XCTAssertNil(markerParameters)
        XCTAssertNil(markerParametersByCoordinate)
        XCTAssertNil(referenceMetadataByEntityKey)
        XCTAssertNil(markerParametersByEntityKey)
        XCTAssertEqual(mock.routeByKeyCalls, ["missing-route"])
        XCTAssertEqual(mock.routeMetadataByKeyCalls, ["missing-route"])
        XCTAssertEqual(mock.routeParametersByKeyCalls, ["missing-route|backup"])
        XCTAssertEqual(mock.referenceByIDCalls, ["missing-marker"])
        XCTAssertEqual(mock.referenceCalloutByIDCalls, ["missing-marker"])
        XCTAssertEqual(mock.distanceToClosestLocationCalls, ["missing-marker"])
        XCTAssertEqual(mock.referenceMetadataByIDCalls, ["missing-marker"])
        XCTAssertEqual(mock.markerParametersByIDCalls, ["missing-marker"])
        XCTAssertEqual(mock.markerParametersByCoordinateCalls, ["47.62,-122.35"])
        XCTAssertEqual(mock.referenceMetadataByEntityKeyCalls, ["missing-entity-key"])
        XCTAssertEqual(mock.markerParametersByEntityKeyCalls, ["missing-entity-key"])
    }

    func testSpatialWriteAsyncDispatchesToConfiguredContract() async throws {
        let readMock = MockSpatialReadContract()
        let writeMock = MockSpatialWriteContract()
        let maintenanceMock = MockSpatialMaintenanceWriteContract()
        writeMock.markerIDsByEntityKey["entity-1"] = "marker-1"
        writeMock.nextTemporaryID = "temp-marker-id"
        var route = Route()
        route.id = "route-async-1"

        configureSpatialData(spatialRead: readMock,
                             spatialWrite: writeMock,
                             spatialMaintenanceWrite: maintenanceMock,
                             restoreCachedAddresses: { addresses in
                                 try await maintenanceMock.restoreCachedAddresses(addresses)
                             })

        try await DataContractRegistry.spatialData.addRoute(route)
        try await DataContractRegistry.spatialData.importRouteFromCloud(route)
        try await DataContractRegistry.spatialData.importReferenceEntityFromCloud(markerParameters: MarkerParameters(name: "Marker Import",
                                                                                                                                  latitude: 47.62,
                                                                                                                                  longitude: -122.35),
                                                                                              entity: GenericLocation(lat: 47.62,
                                                                                                                      lon: -122.35))
        var updatedRoute = route
        updatedRoute.name = "Updated Route"
        updatedRoute.routeDescription = "Updated Description"
        try await DataContractRegistry.spatialData.updateRoute(updatedRoute)
        try await DataContractRegistry.spatialData.deleteRoute(id: route.id)
        let markerFromEntity = try await DataContractRegistry.spatialData.addReferenceEntity(entityKey: "entity-1",
                                                                                               nickname: "Test",
                                                                                               estimatedAddress: "123 Main",
                                                                                               annotation: nil)
        let markerFromLocation = try await DataContractRegistry.spatialData.addReferenceEntity(location: GenericLocation(lat: 47.62,
                                                                                                         lon: -122.35),
                                                                                                nickname: "Nearby",
                                                                                                estimatedAddress: "1st Ave",
                                                                                                annotation: nil)
        let temporaryMarkerFromEntity = try await DataContractRegistry.spatialData.addTemporaryReferenceEntity(entityKey: "entity-1",
                                                                                                                estimatedAddress: "123 Main")
        let temporaryMarkerFromLocation = try await DataContractRegistry.spatialData.addTemporaryReferenceEntity(location: GenericLocation(lat: 47.62,
                                                                                                                           lon: -122.35),
                                                                                                                  nickname: "Nearby",
                                                                                                                  estimatedAddress: "1st Ave")
        try await DataContractRegistry.spatialData.updateReferenceEntity(id: markerFromEntity,
                                                                          location: SSGeoCoordinate(latitude: 47.62, longitude: -122.35),
                                                                          nickname: "Updated",
                                                                          estimatedAddress: "1st Ave",
                                                                          annotation: nil)
        try await DataContractRegistry.spatialData.markRouteSelected(id: route.id)
        try await DataContractRegistry.spatialData.markReferenceEntitySelected(id: markerFromEntity)
        try await DataContractRegistry.spatialData.setReferenceEntityTemporary(id: markerFromEntity, temporary: true)
        try await DataContractRegistry.spatialData.markPointOfInterestSelected(entityKey: "entity-1")
        try await DataContractRegistry.spatialData.removeTemporaryReferenceEntities()
        try await DataContractRegistry.spatialData.removeAllReferenceEntities()
        try await DataContractRegistry.spatialData.removeAllRoutes()
        try await DataContractRegistry.spatialData.clearNewReferenceEntitiesAndRoutes()
        let firstAddress = SSDataContracts.AddressCacheRecord(key: "address-1",
                                              lastSelectedDate: nil,
                                              name: "Address 1",
                                              estimatedAddress: SSDataContracts.EstimatedAddressReadData(addressLine: "1 Main",
                                                                                         streetName: "Main",
                                                                                         subThoroughfare: nil),
                                              coordinate: SSGeoCoordinate(latitude: 47.62, longitude: -122.35),
                                              centroidCoordinate: SSGeoCoordinate(latitude: 47.62, longitude: -122.35),
                                              searchString: nil)
        let secondAddress = SSDataContracts.AddressCacheRecord(key: "address-2",
                                               lastSelectedDate: nil,
                                               name: "Address 2",
                                               estimatedAddress: SSDataContracts.EstimatedAddressReadData(addressLine: "2 Main",
                                                                                          streetName: "Main",
                                                                                          subThoroughfare: nil),
                                               coordinate: SSGeoCoordinate(latitude: 47.63, longitude: -122.36),
                                               centroidCoordinate: SSGeoCoordinate(latitude: 47.63, longitude: -122.36),
                                               searchString: nil)
        try await StorageServiceRegistry.references.restoreCachedAddresses([firstAddress, secondAddress])
        try await DataContractRegistry.spatialData.cleanCorruptReferenceEntities()
        try await DataContractRegistry.spatialData.removeReferenceEntity(id: markerFromEntity)

        XCTAssertEqual(markerFromEntity, "marker-1")
        XCTAssertEqual(markerFromLocation, "temp-marker-id")
        XCTAssertEqual(temporaryMarkerFromEntity, "marker-1")
        XCTAssertEqual(temporaryMarkerFromLocation, "temp-marker-id")
        XCTAssertEqual(writeMock.addRouteCalls, [route.id])
        XCTAssertEqual(maintenanceMock.importRouteFromCloudCalls, [route.id])
        XCTAssertEqual(maintenanceMock.importReferenceEntityFromCloudCalls.count, 1)
        XCTAssertEqual(writeMock.updateRouteCalls, [route.id])
        XCTAssertEqual(writeMock.deleteRouteCalls, [route.id])
        XCTAssertEqual(writeMock.addReferenceEntityByEntityKeyCalls, ["entity-1"])
        XCTAssertEqual(writeMock.addReferenceEntityByLocationCalls, ["47.62,-122.35"])
        XCTAssertEqual(writeMock.addTemporaryReferenceEntityByEntityKeyCalls, ["entity-1"])
        XCTAssertEqual(writeMock.addTemporaryReferenceEntityByLocationCalls, ["47.62,-122.35"])
        XCTAssertEqual(writeMock.updateReferenceEntityCalls, ["marker-1"])
        XCTAssertEqual(writeMock.markRouteSelectedCalls, [route.id])
        XCTAssertEqual(writeMock.markReferenceEntitySelectedCalls, ["marker-1"])
        XCTAssertEqual(writeMock.setReferenceEntityTemporaryCalls.map(\.id), ["marker-1"])
        XCTAssertEqual(writeMock.setReferenceEntityTemporaryCalls.map(\.temporary), [true])
        XCTAssertEqual(writeMock.markPointOfInterestSelectedCalls, ["entity-1"])
        XCTAssertEqual(maintenanceMock.removeTemporaryReferenceEntitiesCalls, 1)
        XCTAssertEqual(maintenanceMock.removeAllReferenceEntitiesCalls, 1)
        XCTAssertEqual(maintenanceMock.removeAllRoutesCalls, 1)
        XCTAssertEqual(maintenanceMock.clearNewReferenceEntitiesAndRoutesCalls, 1)
        XCTAssertEqual(maintenanceMock.restoreCachedAddressCounts, [2])
        XCTAssertEqual(maintenanceMock.cleanCorruptReferenceEntitiesCalls, 1)
        XCTAssertEqual(writeMock.removeReferenceEntityCalls, ["marker-1"])
    }

    func testDefaultSpatialMaintenanceWriteImportHydratesFirstWaypointFromConfiguredAsyncRead() async throws {
        let readMock = MockSpatialReadContract()
        let markerID = "contract-read-marker-\(UUID().uuidString)"
        let markerCoordinate = CLLocationCoordinate2D(latitude: 47.6205, longitude: -122.3493)
        let fallbackCoordinate = CLLocationCoordinate2D(latitude: 10.0, longitude: 20.0)
        let marker = RealmReferenceEntity(coordinate: markerCoordinate)
        marker.id = markerID
        readMock.referenceByID[markerID] = marker

        configureSpatialData(spatialRead: readMock)

        let imported = ImportedLocationDetail(nickname: "Imported Waypoint", annotation: "Fallback Coordinate")
        let importedDetail = LocationDetail(location: CLLocation(latitude: fallbackCoordinate.latitude,
                                                                 longitude: fallbackCoordinate.longitude),
                                            imported: imported,
                                            telemetryContext: nil)
        let waypoint = RouteWaypoint(index: 0,
                                     markerId: markerID,
                                     importedReferenceEntity: ReferenceEntity(id: markerID,
                                                                              entityKey: importedDetail.entity?.key,
                                                                              lastUpdatedDate: importedDetail.lastUpdatedDate,
                                                                              lastSelectedDate: nil,
                                                                              isNew: importedDetail.isNew,
                                                                              isTemp: true,
                                                                              coordinate: SSGeoCoordinate(latitude: importedDetail.location.coordinate.latitude,
                                                                                                         longitude: importedDetail.location.coordinate.longitude),
                                                                              nickname: importedDetail.nickname,
                                                                              estimatedAddress: importedDetail.estimatedAddress,
                                                                              annotation: importedDetail.annotation))
        let routeID = "contract-read-route-\(UUID().uuidString)"
        var route = Route()
        route.id = routeID
        route.name = "Contract Read Hydration"
        route.waypoints = [waypoint]

        defer {
            deletePersistedRouteIfPresent(id: routeID)
        }

        try await DataContractRegistry.spatialData.importRouteFromCloud(route)

        guard let persistedRoute = Route.object(forPrimaryKey: routeID) else {
            XCTFail("Expected imported route to be persisted")
            return
        }

        XCTAssertEqual(readMock.referenceByIDCalls, [markerID])
        XCTAssertEqual(persistedRoute.firstWaypointLatitude ?? 0, markerCoordinate.latitude, accuracy: 0.000_001)
        XCTAssertEqual(persistedRoute.firstWaypointLongitude ?? 0, markerCoordinate.longitude, accuracy: 0.000_001)
        XCTAssertNotEqual(persistedRoute.firstWaypointLatitude ?? 0, fallbackCoordinate.latitude, accuracy: 0.000_001)
        XCTAssertNotEqual(persistedRoute.firstWaypointLongitude ?? 0, fallbackCoordinate.longitude, accuracy: 0.000_001)
    }

    private func deletePersistedRouteIfPresent(id: String) {
        guard let database = try? RealmHelper.getDatabaseRealm(),
              let route = database.object(ofType: RealmRoute.self, forPrimaryKey: id) else {
            return
        }

        try? database.write {
            database.delete(route)
        }
    }
}

@MainActor
private final class InMemorySpatialContractStore: SpatialReadContract,
                                                  SpatialWriteContract,
                                                  SpatialMaintenanceWriteContract {
    private var routesByID: [String: Route] = [:]
    private var referenceByID: [String: ReferenceEntity] = [:]
    private var referenceIDByEntityKey: [String: String] = [:]
    private var addressCacheRecords: [SSDataContracts.AddressCacheRecord] = []
    private var poiByEntityKey: [String: POI] = [:]
    private var destinationReferenceID: String?

    var restoredAddressCount: Int {
        addressCacheRecords.count
    }

    func setDestinationReferenceIDForTesting(_ id: String?) {
        destinationReferenceID = id
    }

    func removeAllTemporaryReferenceEntities() async throws {
        let temporaryReferenceIDs = referenceByID.values.filter(\.isTemp).map(\.id)
        for id in temporaryReferenceIDs {
            if let removed = referenceByID.removeValue(forKey: id),
               let entityKey = removed.entityKey {
                referenceIDByEntityKey.removeValue(forKey: entityKey)
                poiByEntityKey.removeValue(forKey: entityKey)
            }
        }

        if let destinationReferenceID, temporaryReferenceIDs.contains(destinationReferenceID) {
            self.destinationReferenceID = nil
        }
    }

    func removeTemporaryReferenceEntities() async throws {
        try await removeAllTemporaryReferenceEntities()
    }

    // MARK: - Route Reads

    func routes() async -> [Route] {
        routesByID.values.sorted(by: { $0.id < $1.id })
    }

    func route(byKey key: String) async -> Route? {
        routesByID[key]
    }

    func routeMetadata(byKey key: String) async -> SSDataContracts.RouteReadMetadata? {
        guard let route = routesByID[key] else {
            return nil
        }

        return SSDataContracts.RouteReadMetadata(id: route.id, lastUpdatedDate: route.lastUpdatedDate)
    }

    func routeParameters(byKey key: String, context: RouteParameters.Context) async -> RouteParameters? {
        guard let route = routesByID[key] else {
            return nil
        }

        return routeParameters(for: route, context: context)
    }

    func routeParametersForBackup() async -> [RouteParameters] {
        routesByID.values
            .sorted(by: { $0.id < $1.id })
            .compactMap { routeParameters(for: $0, context: .backup) }
    }

    func routes(containingMarkerID markerID: String) async -> [Route] {
        routesByID.values
            .filter { route in
                route.waypoints.contains(where: { $0.markerId == markerID })
            }
            .sorted(by: { $0.id < $1.id })
    }

    // MARK: - Reference Reads

    func referenceEntity(byID id: String) async -> ReferenceEntity? {
        referenceByID[id]
    }

    func referenceCallout(byID id: String) async -> SSDataContracts.ReferenceCalloutReadData? {
        guard let reference = referenceByID[id] else {
            return nil
        }

        let superCategory = reference.entityKey
            .flatMap { poiByEntityKey[$0]?.superCategory } ?? "undefined"
        return SSDataContracts.ReferenceCalloutReadData(name: displayName(for: reference), superCategory: superCategory)
    }

    func distanceToClosestLocation(forMarkerID id: String, from location: SSGeoLocation) async -> Double? {
        guard let reference = referenceByID[id] else {
            return nil
        }

        return SSGeoMath.distanceMeters(from: location.coordinate, to: reference.coordinate)
    }

    func referenceMetadata(byID id: String) async -> SSDataContracts.ReferenceReadMetadata? {
        guard let reference = referenceByID[id] else {
            return nil
        }

        return SSDataContracts.ReferenceReadMetadata(id: reference.id, lastUpdatedDate: reference.lastUpdatedDate)
    }

    func referenceMetadata(byEntityKey key: String) async -> SSDataContracts.ReferenceReadMetadata? {
        guard let id = referenceIDByEntityKey[key], let reference = referenceByID[id] else {
            return nil
        }

        return SSDataContracts.ReferenceReadMetadata(id: reference.id, lastUpdatedDate: reference.lastUpdatedDate)
    }

    func markerParameters(byID id: String) async -> MarkerParameters? {
        guard let reference = referenceByID[id] else {
            return nil
        }

        return MarkerParameters(name: displayName(for: reference),
                                latitude: reference.latitude,
                                longitude: reference.longitude)
    }

    func markerParameters(byCoordinate coordinate: SSGeoCoordinate) async -> MarkerParameters? {
        guard let reference = referenceByID.values.first(where: { $0.coordinate == coordinate }) else {
            return nil
        }

        return MarkerParameters(name: displayName(for: reference),
                                latitude: reference.latitude,
                                longitude: reference.longitude)
    }

    func markerParameters(byEntityKey key: String) async -> MarkerParameters? {
        guard let id = referenceIDByEntityKey[key], let reference = referenceByID[id] else {
            return nil
        }

        return MarkerParameters(name: displayName(for: reference),
                                latitude: reference.latitude,
                                longitude: reference.longitude)
    }

    func markerParametersForBackup() async -> [MarkerParameters] {
        referenceByID.values
            .sorted(by: { $0.id < $1.id })
            .map {
                MarkerParameters(name: displayName(for: $0),
                                 latitude: $0.latitude,
                                 longitude: $0.longitude)
            }
    }

    func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? {
        guard let id = referenceIDByEntityKey[key] else {
            return nil
        }

        return referenceByID[id]
    }

    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? {
        referenceByID.values.first(where: { $0.coordinate == coordinate })
    }

    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? {
        let coordinate = makeSSGeoCoordinate(location.location.coordinate)
        return referenceByID.values.first(where: { $0.coordinate == coordinate })
    }

    func referenceEntities() async -> [ReferenceEntity] {
        referenceByID.values.sorted(by: { $0.id < $1.id })
    }

    func cachedAddressRecords() async -> [SSDataContracts.AddressCacheRecord] {
        addressCacheRecords
    }

    func recentlySelectedPOIs() async -> [POI] {
        []
    }

    func estimatedAddress(near location: SSGeoLocation) async -> SSDataContracts.EstimatedAddressReadData? {
        nil
    }

    func referenceEntities(near coordinate: SSGeoCoordinate, rangeMeters: Double) async -> [ReferenceEntity] {
        referenceByID.values
            .filter { reference in
                SSGeoMath.distanceMeters(from: reference.coordinate, to: coordinate) <= rangeMeters
            }
            .sorted(by: { $0.id < $1.id })
    }

    func poi(byKey key: String) async -> POI? {
        poiByEntityKey[key]
    }

    func syncPointOfInterest(byKey key: String?) -> POI? {
        guard let key else {
            return nil
        }

        return poiByEntityKey[key]
    }

    // MARK: - Graph Reads

    func road(byKey key: String) async -> Road? {
        nil
    }

    func syncRoadType(forKey key: String) -> String? {
        nil
    }

    func syncRoadIsRoundabout(forKey key: String) -> Bool {
        false
    }

    func syncRoadCoordinates(forKey key: String) -> [CLLocationCoordinate2D]? {
        nil
    }

    func roadType(forKey key: String) async -> String? {
        nil
    }

    func roadIsRoundabout(forKey key: String) async -> Bool {
        false
    }

    func roadCoordinates(forKey key: String) async -> [SSGeoCoordinate]? {
        nil
    }

    func intersections(forRoadKey key: String) async -> [SoundscapeIOSData.Intersection] {
        []
    }

    func syncIntersections(forRoadKey key: String) -> [SoundscapeIOSData.Intersection] {
        []
    }

    func roads(forIntersectionKey key: String) async -> [Road] {
        []
    }

    func syncRoads(forIntersectionKey key: String) -> [Road] {
        []
    }

    func intersection(forRoadKey key: String, at coordinate: SSGeoCoordinate) async -> SoundscapeIOSData.Intersection? {
        nil
    }

    func intersections(forRoadKey key: String, in region: SSDataContracts.SpatialIntersectionRegion) async -> [SoundscapeIOSData.Intersection]? {
        []
    }

    // MARK: - Tile Reads

    func syncMarkersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity] {
        let ssGeoCoordinate = SSGeoCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
        return referenceByID.values
            .filter { reference in
                SSGeoMath.distanceMeters(from: reference.coordinate, to: ssGeoCoordinate) <= range
            }
            .sorted(by: { $0.id < $1.id })
    }

    func syncTileSnapshots(around location: CLLocation,
                           radius: CLLocationDistance,
                           zoomLevel: UInt) -> [SpatialDataTileSnapshot] {
        []
    }

    func tileSnapshots(around location: SSGeoLocation, radiusMeters: Double, zoomLevel: UInt) async -> [SpatialDataTileSnapshot] {
        []
    }

    func tiles(forDestinations: Bool, forReferences: Bool, at zoomLevel: UInt, destination: ReferenceEntity?) async -> Set<VectorTile> {
        []
    }

    func genericLocations(near location: SSGeoLocation, rangeMeters: Double?) async -> [POI] {
        let maxRange = rangeMeters ?? .greatestFiniteMagnitude

        return referenceByID.values.compactMap { reference in
            let distance = SSGeoMath.distanceMeters(from: location.coordinate, to: reference.coordinate)
            guard distance <= maxRange else {
                return nil
            }

            return GenericLocation(ref: reference)
        }
    }

    func syncGenericLocations(near location: CLLocation, range: CLLocationDistance?) -> [POI] {
        let maxRange = range ?? .greatestFiniteMagnitude
        let ssGeoCoordinate = SSGeoCoordinate(latitude: location.coordinate.latitude,
                                              longitude: location.coordinate.longitude)

        return referenceByID.values.compactMap { reference in
            let distance = SSGeoMath.distanceMeters(from: ssGeoCoordinate, to: reference.coordinate)
            guard distance <= maxRange else {
                return nil
            }

            return GenericLocation(ref: reference)
        }
    }

    // MARK: - Writes

    func addRoute(_ route: Route) async throws {
        if let existingRoute = routesByID[route.id] {
            routesByID[route.id] = updatedRouteSnapshot(existing: existingRoute,
                                                        incoming: route,
                                                        updatedAt: Date())
            return
        }

        routesByID[route.id] = routeSnapshot(route)
    }

    func markRouteSelected(id: String) async throws {
        guard var route = routesByID[id] else {
            throw RouteDataError.doesNotExist
        }

        route.lastSelectedDate = Date()
        routesByID[id] = route
    }

    func deleteRoute(id: String) async throws {
        routesByID.removeValue(forKey: id)
    }

    func updateRoute(_ route: Route) async throws {
        guard let existingRoute = routesByID[route.id] else {
            throw RouteDataError.doesNotExist
        }

        routesByID[route.id] = updatedRouteSnapshot(existing: existingRoute,
                                                    incoming: route,
                                                    updatedAt: Date())
    }

    func addReferenceEntity(entityKey: String, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        if let existingID = referenceIDByEntityKey[entityKey], let existing = referenceByID[existingID] {
            let updated = makeReferenceEntity(id: existing.id,
                                              entityKey: entityKey,
                                              coordinate: existing.coordinate,
                                              nickname: nickname ?? existing.nickname,
                                              estimatedAddress: estimatedAddress ?? existing.estimatedAddress,
                                              annotation: annotation ?? existing.annotation,
                                              isTemp: existing.isTemp)
            store(updated)
            return updated.id
        }

        let reference = makeReferenceEntity(id: UUID().uuidString,
                                            entityKey: entityKey,
                                            coordinate: SSGeoCoordinate(latitude: 0, longitude: 0),
                                            nickname: nickname,
                                            estimatedAddress: estimatedAddress,
                                            annotation: annotation,
                                            isTemp: false)
        store(reference)
        return reference.id
    }

    func addReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        let reference = makeReferenceEntity(id: UUID().uuidString,
                                            entityKey: nil,
                                            coordinate: makeSSGeoCoordinate(location.location.coordinate),
                                            nickname: nickname,
                                            estimatedAddress: estimatedAddress,
                                            annotation: annotation,
                                            isTemp: false)
        store(reference)
        return reference.id
    }

    func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String {
        if let existingID = referenceIDByEntityKey[entityKey], let existing = referenceByID[existingID] {
            let updated = makeReferenceEntity(id: existing.id,
                                              entityKey: entityKey,
                                              coordinate: existing.coordinate,
                                              nickname: existing.nickname,
                                              estimatedAddress: estimatedAddress ?? existing.estimatedAddress,
                                              annotation: existing.annotation,
                                              isTemp: true)
            store(updated)
            return updated.id
        }

        let reference = makeReferenceEntity(id: UUID().uuidString,
                                            entityKey: entityKey,
                                            coordinate: SSGeoCoordinate(latitude: 0, longitude: 0),
                                            nickname: nil,
                                            estimatedAddress: estimatedAddress,
                                            annotation: nil,
                                            isTemp: true)
        store(reference)
        return reference.id
    }

    func addTemporaryReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?) async throws -> String {
        let reference = makeReferenceEntity(id: UUID().uuidString,
                                            entityKey: nil,
                                            coordinate: makeSSGeoCoordinate(location.location.coordinate),
                                            nickname: nickname,
                                            estimatedAddress: estimatedAddress,
                                            annotation: nil,
                                            isTemp: true)
        store(reference)
        return reference.id
    }

    func updateReferenceEntity(id: String, location: SSGeoCoordinate?, nickname: String?, estimatedAddress: String?, annotation: String?) async throws {
        guard let existing = referenceByID[id] else {
            return
        }
        let locationDidChange = location != nil && location != existing.coordinate

        let updated = makeReferenceEntity(id: id,
                                          entityKey: existing.entityKey,
                                          coordinate: location ?? existing.coordinate,
                                          nickname: nickname ?? existing.nickname,
                                          estimatedAddress: estimatedAddress ?? existing.estimatedAddress,
                                          annotation: annotation ?? existing.annotation,
                                          isTemp: false)
        store(updated)

        if locationDidChange {
            refreshFirstWaypointCoordinatesForRoutes(withFirstMarkerID: id, updatedAt: Date())
        }
    }

    func removeAllReferenceEntities() async throws {
        referenceByID.removeAll()
        referenceIDByEntityKey.removeAll()
        poiByEntityKey.removeAll()
    }

    func importRouteFromCloud(_ route: Route) async throws {
        routesByID[route.id] = routeSnapshot(route)
    }

    func importReferenceEntityFromCloud(markerParameters: MarkerParameters, entity: POI) async throws {
        guard let markerID = markerParameters.id else {
            return
        }

        let reference = makeReferenceEntity(id: markerID,
                                            entityKey: entity.key,
                                            coordinate: SSGeoCoordinate(latitude: markerParameters.location.coordinate.latitude,
                                                                        longitude: markerParameters.location.coordinate.longitude),
                                            nickname: markerParameters.nickname,
                                            estimatedAddress: markerParameters.estimatedAddress,
                                            annotation: markerParameters.annotation,
                                            isTemp: false)
        store(reference)
    }

    func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
        if let entity = location.entity,
           let poi = poiByEntityKey[entity.lookupInformation] {
            return poi
        }

        return GenericLocation(lat: location.coordinate.latitude,
                               lon: location.coordinate.longitude,
                               name: location.name)
    }

    func removeAllRoutes() async throws {
        routesByID.removeAll()
    }

    func clearNewReferenceEntitiesAndRoutes() async throws {
        routesByID = Dictionary(uniqueKeysWithValues: routesByID.map { key, route in
            var clearedRoute = route
            clearedRoute.isNew = false
            return (key, clearedRoute)
        })

        referenceByID = Dictionary(uniqueKeysWithValues: referenceByID.map { key, reference in
            let clearedReference = ReferenceEntity(id: reference.id,
                                                   entityKey: reference.entityKey,
                                                   lastUpdatedDate: reference.lastUpdatedDate,
                                                   lastSelectedDate: reference.lastSelectedDate,
                                                   isNew: false,
                                                   isTemp: reference.isTemp,
                                                   coordinate: reference.coordinate,
                                                   nickname: reference.nickname,
                                                   estimatedAddress: reference.estimatedAddress,
                                                   annotation: reference.annotation)
            return (key, clearedReference)
        })
    }

    func restoreCachedAddresses(_ addresses: [SSDataContracts.AddressCacheRecord]) async throws {
        addressCacheRecords = addresses
    }

    func cleanCorruptReferenceEntities() async throws {
        let validReferences = referenceByID.values.filter {
            let coordinate = CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
            return CLLocationCoordinate2DIsValid(coordinate)
                && coordinate.latitude != 0.0
                && coordinate.longitude != 0.0
        }
        let validReferenceIDs = Set(validReferences.map { $0.id })
        let removedReferenceIDs = referenceByID.keys.filter { validReferenceIDs.contains($0) == false }

        referenceByID = Dictionary(uniqueKeysWithValues: validReferences.map { ($0.id, $0) })
        referenceIDByEntityKey = Dictionary(uniqueKeysWithValues: validReferences.compactMap {
            guard let entityKey = $0.entityKey else {
                return nil
            }
            return (entityKey, $0.id)
        })
        poiByEntityKey = Dictionary(uniqueKeysWithValues: validReferences.compactMap { reference in
            guard let entityKey = reference.entityKey else {
                return nil
            }

            let poi = GenericLocation(coordinate: reference.coordinate,
                                      name: reference.nickname ?? "",
                                      address: reference.estimatedAddress)
            poi.key = entityKey
            return (entityKey, poi)
        })

        let cleanedAt = Date()
        removedReferenceIDs.forEach { referenceID in
            removeWaypointFromAllRoutes(markerID: referenceID, updatedAt: cleanedAt)
        }
    }

    func markReferenceEntitySelected(id: String) async throws {}

    func setReferenceEntityTemporary(id: String, temporary: Bool) async throws {
        guard let existing = referenceByID[id] else {
            return
        }

        let updated = ReferenceEntity(id: existing.id,
                                      entityKey: existing.entityKey,
                                      lastUpdatedDate: existing.lastUpdatedDate,
                                      lastSelectedDate: existing.lastSelectedDate,
                                      isNew: temporary ? false : existing.isNew,
                                      isTemp: temporary,
                                      coordinate: existing.coordinate,
                                      nickname: existing.nickname,
                                      estimatedAddress: existing.estimatedAddress,
                                      annotation: existing.annotation)
        store(updated)
    }

    func markPointOfInterestSelected(entityKey: String) async throws {}

    func removeReferenceEntity(id: String) async throws {
        if destinationReferenceID == id, let existing = referenceByID[id] {
            if existing.isTemp == false {
                referenceByID[id] = ReferenceEntity(id: existing.id,
                                                    entityKey: existing.entityKey,
                                                    lastUpdatedDate: existing.lastUpdatedDate,
                                                    lastSelectedDate: existing.lastSelectedDate,
                                                    isNew: false,
                                                    isTemp: true,
                                                    coordinate: existing.coordinate,
                                                    nickname: existing.nickname,
                                                    estimatedAddress: existing.estimatedAddress,
                                                    annotation: existing.annotation)
            }
            return
        }

        guard let removed = referenceByID.removeValue(forKey: id) else {
            return
        }

        if let entityKey = removed.entityKey {
            referenceIDByEntityKey.removeValue(forKey: entityKey)
            poiByEntityKey.removeValue(forKey: entityKey)
        }

        removeWaypointFromAllRoutes(markerID: id, updatedAt: Date())
    }

    // MARK: - Helpers

    private func makeReferenceEntity(id: String,
                                     entityKey: String?,
                                     coordinate: SSGeoCoordinate,
                                     nickname: String?,
                                     estimatedAddress: String?,
                                     annotation: String?,
                                     isTemp: Bool) -> ReferenceEntity {
        ReferenceEntity(id: id,
                        entityKey: entityKey,
                        lastUpdatedDate: Date(),
                        lastSelectedDate: nil,
                        isNew: false,
                        isTemp: isTemp,
                        coordinate: coordinate,
                        nickname: nickname,
                        estimatedAddress: estimatedAddress,
                        annotation: annotation)
    }

    private func store(_ reference: ReferenceEntity) {
        referenceByID[reference.id] = reference

        guard let entityKey = reference.entityKey else {
            return
        }

        referenceIDByEntityKey[entityKey] = reference.id
        let poi = GenericLocation(coordinate: reference.coordinate,
                                  name: reference.nickname ?? "",
                                  address: reference.estimatedAddress)
        poi.key = entityKey
        poiByEntityKey[entityKey] = poi
    }

    private func displayName(for reference: ReferenceEntity) -> String {
        if let nickname = reference.nickname, nickname.isEmpty == false {
            return nickname
        }

        if let estimatedAddress = reference.estimatedAddress, estimatedAddress.isEmpty == false {
            return estimatedAddress
        }

        return "Marker"
    }

    private func routeSnapshot(_ route: Route) -> Route {
        var snapshot = route
        applyFirstWaypointCoordinate(to: &snapshot, waypoints: route.waypoints)
        return snapshot
    }

    private func routeParameters(for route: Route,
                                 context: RouteParameters.Context) -> RouteParameters? {
        let waypointParameters = route.waypoints.compactMap { waypoint -> RouteWaypointParameters? in
            if context == .backup {
                return RouteWaypointParameters(index: waypoint.index, markerId: waypoint.markerId, marker: nil)
            }

            guard let reference = referenceByID[waypoint.markerId] else {
                return nil
            }

            let marker = MarkerParameters(name: displayName(for: reference),
                                          latitude: reference.latitude,
                                          longitude: reference.longitude)
            return RouteWaypointParameters(index: waypoint.index, markerId: waypoint.markerId, marker: marker)
        }

        guard waypointParameters.count == route.waypoints.count else {
            return nil
        }

        let createdDate = context == .backup ? route.createdDate : nil
        let lastUpdatedDate = context == .backup ? route.lastUpdatedDate : nil
        let lastSelectedDate = context == .backup ? route.lastSelectedDate : nil
        return RouteParameters(id: route.id,
                               name: route.name,
                               routeDescription: route.routeDescription,
                               waypoints: waypointParameters,
                               createdDate: createdDate,
                               lastUpdatedDate: lastUpdatedDate,
                               lastSelectedDate: lastSelectedDate)
    }

    private func updatedRouteSnapshot(existing: Route, incoming: Route, updatedAt: Date) -> Route {
        var updated = existing
        updated.name = incoming.name
        updated.routeDescription = incoming.routeDescription
        updated.waypoints = incoming.waypoints
        updated.reversedRouteId = incoming.reversedRouteId ?? existing.reversedRouteId
        updated.lastUpdatedDate = updatedAt
        applyFirstWaypointCoordinate(to: &updated, waypoints: incoming.waypoints)
        return updated
    }

    private func applyFirstWaypointCoordinate(to route: inout Route, waypoints: [RouteWaypoint]) {
        guard let firstWaypointCoordinate = firstWaypointCoordinate(for: waypoints) else {
            route.firstWaypointLatitude = nil
            route.firstWaypointLongitude = nil
            return
        }

        route.firstWaypointLatitude = firstWaypointCoordinate.latitude
        route.firstWaypointLongitude = firstWaypointCoordinate.longitude
    }

    private func firstWaypointCoordinate(for waypoints: [RouteWaypoint]) -> SSGeoCoordinate? {
        guard let firstWaypoint = waypoints.ordered.first else {
            return nil
        }

        if let markerCoordinate = referenceByID[firstWaypoint.markerId]?.coordinate {
            return markerCoordinate
        }

        return firstWaypoint.importedReferenceEntity?.coordinate
    }

    private func removeWaypointFromAllRoutes(markerID: String, updatedAt: Date) {
        let containingRouteIDs = routesByID.values
            .filter { route in
                route.waypoints.contains(where: { $0.markerId == markerID })
            }
            .map(\.id)

        containingRouteIDs.forEach { routeID in
            guard let route = routesByID[routeID],
                  let updatedRoute = routeRemovingWaypoint(markerID: markerID,
                                                           from: route,
                                                           updatedAt: updatedAt) else {
                return
            }
            routesByID[routeID] = updatedRoute
        }
    }

    private func routeRemovingWaypoint(markerID: String,
                                       from route: Route,
                                       updatedAt: Date) -> Route? {
        guard let waypointArrayIndex = route.waypoints.firstIndex(where: { $0.markerId == markerID }) else {
            return nil
        }

        var updatedRoute = route
        let removedWaypointIndex = updatedRoute.waypoints[waypointArrayIndex].index
        updatedRoute.waypoints.remove(at: waypointArrayIndex)
        for index in updatedRoute.waypoints.indices where updatedRoute.waypoints[index].index > removedWaypointIndex {
            updatedRoute.waypoints[index].index -= 1
        }

        updatedRoute.lastUpdatedDate = updatedAt
        applyFirstWaypointCoordinate(to: &updatedRoute, waypoints: updatedRoute.waypoints)
        return updatedRoute
    }

    private func refreshFirstWaypointCoordinatesForRoutes(withFirstMarkerID markerID: String,
                                                          updatedAt: Date) {
        let routeIDs = routesByID.values
            .filter { route in
                route.waypoints.ordered.first?.markerId == markerID
            }
            .map(\.id)

        routeIDs.forEach { routeID in
            guard var route = routesByID[routeID] else {
                return
            }
            route.lastUpdatedDate = updatedAt
            applyFirstWaypointCoordinate(to: &route, waypoints: route.waypoints)
            routesByID[routeID] = route
        }
    }
}

private struct MockRoad: Road {
    let key: String
    let localizedName: String
    let superCategory: String
    let coordinate: SSGeoCoordinate
    let name: String = ""
    let addressLine: String? = nil
    let roadType: String = "road"
    let isRoundabout: Bool = false
    let roadCoordinates: [CLLocationCoordinate2D]? = nil

    var centroidCoordinate: SSGeoCoordinate {
        coordinate
    }

    func contains(location: SSGeoCoordinate) -> Bool {
        coordinate == location
    }

    func closestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> SSGeoLocation {
        SSGeoLocation(coordinate: coordinate)
    }

    func distanceToClosestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> Double {
        coordinate.distance(to: location.coordinate)
    }

    func bearingToClosestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> Double {
        location.coordinate.initialBearing(to: coordinate)
    }
}

@MainActor
final class InMemorySpatialContractStoreTests: XCTestCase {
    override func setUp() {
        super.setUp()
        DataContractRegistry.configureWithRealmDefaults()
    }

    override func tearDown() {
        StorageServiceRegistry.resetForTesting()
        DataContractRegistry.resetForTesting()
        super.tearDown()
    }

    func testRouteRoundTripWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                             spatialWrite: store,
                             spatialMaintenanceWrite: store)

        var route = Route()
        route.id = "route-in-memory-1"
        route.name = "In Memory Route"
        route.routeDescription = "Initial"

        try await DataContractRegistry.spatialData.addRoute(route)
        let initialRoutes = await DataContractRegistry.spatialData.routes()
        let initialRoute = await DataContractRegistry.spatialData.route(byKey: route.id)
        XCTAssertEqual(initialRoutes.count, 1)
        XCTAssertEqual(initialRoute?.name, "In Memory Route")

        var updatedRoute = route
        updatedRoute.name = "Updated Route"
        updatedRoute.routeDescription = "Updated Description"
        try await DataContractRegistry.spatialData.updateRoute(updatedRoute)
        let persistedUpdatedRoute = await DataContractRegistry.spatialData.route(byKey: route.id)
        let routeMetadata = await DataContractRegistry.spatialData.routeMetadata(byKey: route.id)
        let routeParameters = await DataContractRegistry.spatialData.routeParametersForBackup()
        XCTAssertEqual(persistedUpdatedRoute?.name, "Updated Route")
        XCTAssertEqual(routeMetadata?.id, route.id)
        XCTAssertEqual(routeParameters.count, 1)

        try await DataContractRegistry.spatialData.deleteRoute(id: route.id)
        let deletedRoute = await DataContractRegistry.spatialData.route(byKey: route.id)
        let routesAfterDelete = await DataContractRegistry.spatialData.routes()
        XCTAssertNil(deletedRoute)
        XCTAssertTrue(routesAfterDelete.isEmpty)
    }

    func testRouteWriteContractParityAcrossAddUpdateAndImportWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                                       spatialWrite: store,
                                       spatialMaintenanceWrite: store)

        var route = Route()
        route.id = "route-write-parity-1"
        route.name = "Initial Route"
        route.routeDescription = "Initial Description"
        route.createdDate = Date(timeIntervalSince1970: 1_000)
        route.lastSelectedDate = Date(timeIntervalSince1970: 1_100)
        route.lastUpdatedDate = Date(timeIntervalSince1970: 1_200)

        try await DataContractRegistry.spatialData.addRoute(route)

        var importedRoute = route
        importedRoute.name = "Cloud Route"
        importedRoute.routeDescription = "Cloud Description"
        importedRoute.createdDate = Date(timeIntervalSince1970: 2_000)
        importedRoute.lastSelectedDate = Date(timeIntervalSince1970: 2_100)
        importedRoute.lastUpdatedDate = Date(timeIntervalSince1970: 2_200)
        try await DataContractRegistry.spatialData.importRouteFromCloud(importedRoute)

        guard let cloudPersistedRoute = await DataContractRegistry.spatialData.route(byKey: route.id) else {
            XCTFail("Expected imported route to be persisted")
            return
        }
        XCTAssertEqual(cloudPersistedRoute.name, "Cloud Route")
        XCTAssertEqual(cloudPersistedRoute.routeDescription, "Cloud Description")
        XCTAssertEqual(cloudPersistedRoute.createdDate, importedRoute.createdDate)
        XCTAssertEqual(cloudPersistedRoute.lastSelectedDate, importedRoute.lastSelectedDate)
        XCTAssertEqual(cloudPersistedRoute.lastUpdatedDate, importedRoute.lastUpdatedDate)

        var localUpdateRoute = importedRoute
        localUpdateRoute.name = "Local Updated Route"
        localUpdateRoute.routeDescription = "Local Updated Description"
        localUpdateRoute.createdDate = Date(timeIntervalSince1970: 3_000)
        localUpdateRoute.lastSelectedDate = Date(timeIntervalSince1970: 3_100)
        localUpdateRoute.lastUpdatedDate = Date(timeIntervalSince1970: 3_200)
        let localUpdateStart = Date()
        try await DataContractRegistry.spatialData.updateRoute(localUpdateRoute)
        let localUpdateEnd = Date()

        guard let localUpdatedRoute = await DataContractRegistry.spatialData.route(byKey: route.id) else {
            XCTFail("Expected local update route to be persisted")
            return
        }
        XCTAssertEqual(localUpdatedRoute.name, "Local Updated Route")
        XCTAssertEqual(localUpdatedRoute.routeDescription, "Local Updated Description")
        XCTAssertEqual(localUpdatedRoute.createdDate, importedRoute.createdDate)
        XCTAssertEqual(localUpdatedRoute.lastSelectedDate, importedRoute.lastSelectedDate)
        XCTAssertGreaterThanOrEqual(localUpdatedRoute.lastUpdatedDate, localUpdateStart)
        XCTAssertLessThanOrEqual(localUpdatedRoute.lastUpdatedDate, localUpdateEnd)

        var existingAddRoute = localUpdateRoute
        existingAddRoute.name = "Add Existing Route"
        existingAddRoute.routeDescription = "Add Existing Description"
        existingAddRoute.createdDate = Date(timeIntervalSince1970: 4_000)
        existingAddRoute.lastSelectedDate = Date(timeIntervalSince1970: 4_100)
        existingAddRoute.lastUpdatedDate = Date(timeIntervalSince1970: 4_200)
        let addExistingStart = Date()
        try await DataContractRegistry.spatialData.addRoute(existingAddRoute)
        let addExistingEnd = Date()

        guard let addUpdatedRoute = await DataContractRegistry.spatialData.route(byKey: route.id) else {
            XCTFail("Expected add(existing) route update to be persisted")
            return
        }
        XCTAssertEqual(addUpdatedRoute.name, "Add Existing Route")
        XCTAssertEqual(addUpdatedRoute.routeDescription, "Add Existing Description")
        XCTAssertEqual(addUpdatedRoute.createdDate, importedRoute.createdDate)
        XCTAssertEqual(addUpdatedRoute.lastSelectedDate, importedRoute.lastSelectedDate)
        XCTAssertGreaterThanOrEqual(addUpdatedRoute.lastUpdatedDate, addExistingStart)
        XCTAssertLessThanOrEqual(addUpdatedRoute.lastUpdatedDate, addExistingEnd)
    }

    func testRouteWritesHydrateFirstWaypointCoordinateAcrossAddUpdateAndImportWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                                       spatialWrite: store,
                                       spatialMaintenanceWrite: store)

        let firstMarkerLocation = GenericLocation(lat: 47.6205, lon: -122.3493)
        let secondMarkerLocation = GenericLocation(lat: 47.6301, lon: -122.3402)
        let firstMarkerID = try await DataContractRegistry.spatialData.addReferenceEntity(location: firstMarkerLocation,
                                                                                            nickname: "First Marker",
                                                                                            estimatedAddress: nil,
                                                                                            annotation: nil)
        let secondMarkerID = try await DataContractRegistry.spatialData.addReferenceEntity(location: secondMarkerLocation,
                                                                                             nickname: "Second Marker",
                                                                                             estimatedAddress: nil,
                                                                                             annotation: nil)

        var firstWaypoint = RouteWaypoint()
        firstWaypoint.index = 0
        firstWaypoint.markerId = firstMarkerID

        var secondWaypoint = RouteWaypoint()
        secondWaypoint.index = 1
        secondWaypoint.markerId = secondMarkerID

        var route = Route()
        route.id = "route-waypoint-coordinate-parity"
        route.name = "Waypoint Coordinate Route"
        route.waypoints = [firstWaypoint, secondWaypoint]
        route.firstWaypointLatitude = nil
        route.firstWaypointLongitude = nil

        try await DataContractRegistry.spatialData.addRoute(route)

        guard let addedRoute = await DataContractRegistry.spatialData.route(byKey: route.id) else {
            XCTFail("Expected added route to be persisted")
            return
        }
        XCTAssertEqual(addedRoute.firstWaypointLatitude ?? 0, firstMarkerLocation.location.coordinate.latitude, accuracy: 0.000_001)
        XCTAssertEqual(addedRoute.firstWaypointLongitude ?? 0, firstMarkerLocation.location.coordinate.longitude, accuracy: 0.000_001)

        firstWaypoint.index = 1
        secondWaypoint.index = 0
        var updatedRoute = route
        updatedRoute.waypoints = [secondWaypoint, firstWaypoint]
        updatedRoute.firstWaypointLatitude = nil
        updatedRoute.firstWaypointLongitude = nil
        try await DataContractRegistry.spatialData.updateRoute(updatedRoute)

        guard let locallyUpdatedRoute = await DataContractRegistry.spatialData.route(byKey: route.id) else {
            XCTFail("Expected locally updated route to be persisted")
            return
        }
        XCTAssertEqual(locallyUpdatedRoute.firstWaypointLatitude ?? 0, secondMarkerLocation.location.coordinate.latitude, accuracy: 0.000_001)
        XCTAssertEqual(locallyUpdatedRoute.firstWaypointLongitude ?? 0, secondMarkerLocation.location.coordinate.longitude, accuracy: 0.000_001)

        var importedRoute = route
        importedRoute.waypoints = [firstWaypoint, secondWaypoint]
        importedRoute.firstWaypointLatitude = 0
        importedRoute.firstWaypointLongitude = 0
        try await DataContractRegistry.spatialData.importRouteFromCloud(importedRoute)

        guard let cloudImportedRoute = await DataContractRegistry.spatialData.route(byKey: route.id) else {
            XCTFail("Expected cloud imported route to be persisted")
            return
        }
        XCTAssertEqual(cloudImportedRoute.firstWaypointLatitude ?? 0, secondMarkerLocation.location.coordinate.latitude, accuracy: 0.000_001)
        XCTAssertEqual(cloudImportedRoute.firstWaypointLongitude ?? 0, secondMarkerLocation.location.coordinate.longitude, accuracy: 0.000_001)
    }

    func testMarkerReadWriteAndRangeQueriesWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                                       spatialWrite: store,
                                       spatialMaintenanceWrite: store)

        let nearLocation = GenericLocation(lat: 47.6205, lon: -122.3493)
        let farLocation = GenericLocation(lat: 47.7010, lon: -122.3500)

        let nearID = try await DataContractRegistry.spatialData.addReferenceEntity(location: nearLocation,
                                                                                     nickname: "Near",
                                                                                     estimatedAddress: "Near Address",
                                                                                     annotation: nil)
        let farID = try await DataContractRegistry.spatialData.addReferenceEntity(location: farLocation,
                                                                                    nickname: "Far",
                                                                                    estimatedAddress: "Far Address",
                                                                                    annotation: nil)

        let nearby = await DataContractRegistry.spatialData.referenceEntities(near: SSGeoCoordinate(latitude: 47.6205,
                                                                                                     longitude: -122.3493),
                                                                              rangeMeters: 100)
        XCTAssertTrue(nearby.contains(where: { $0.id == nearID }))
        XCTAssertFalse(nearby.contains(where: { $0.id == farID }))

        let distance = await DataContractRegistry.spatialData.distanceToClosestLocation(forMarkerID: nearID,
                                                                                        from: SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 47.6205,
                                                                                                                                         longitude: -122.3493)))
        XCTAssertEqual(distance ?? -1, 0, accuracy: 0.1)
        let markerParameters = await DataContractRegistry.spatialData.markerParameters(byID: nearID)
        XCTAssertNotNil(markerParameters)

        try await DataContractRegistry.spatialData.updateReferenceEntity(id: nearID,
                                                                          location: nil,
                                                                          nickname: "Near Updated",
                                                                          estimatedAddress: nil,
                                                                          annotation: nil)
        let updatedReference = await DataContractRegistry.spatialData.referenceEntity(byID: nearID)
        XCTAssertEqual(updatedReference?.nickname, "Near Updated")

        try await DataContractRegistry.spatialData.removeReferenceEntity(id: nearID)
        let removedTemporaryReference = await DataContractRegistry.spatialData.referenceEntity(byID: nearID)
        let retainedReference = await DataContractRegistry.spatialData.referenceEntity(byID: farID)
        XCTAssertNil(removedTemporaryReference)
        XCTAssertNotNil(retainedReference)
    }

    func testRouteContainsMarkerAndAddressRestoreWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                             spatialWrite: store,
                             spatialMaintenanceWrite: store,
                             restoreCachedAddresses: { addresses in
                                 try await store.restoreCachedAddresses(addresses)
                             })

        let markerID = try await DataContractRegistry.spatialData.addReferenceEntity(entityKey: "entity-marker-1",
                                                                                       nickname: "Marker",
                                                                                       estimatedAddress: "Marker Address",
                                                                                       annotation: nil)
        var waypoint = RouteWaypoint()
        waypoint.index = 0
        waypoint.markerId = markerID

        var route = Route()
        route.id = "route-with-marker"
        route.name = "Marker Route"
        route.waypoints.append(waypoint)
        try await DataContractRegistry.spatialData.addRoute(route)

        let containing = await DataContractRegistry.spatialData.routes(containingMarkerID: markerID)
        XCTAssertEqual(containing.map(\.id), ["route-with-marker"])

        let firstAddress = SSDataContracts.AddressCacheRecord(key: "address-1",
                                              lastSelectedDate: nil,
                                              name: "Address 1",
                                              estimatedAddress: SSDataContracts.EstimatedAddressReadData(addressLine: "1 Main",
                                                                                         streetName: "Main",
                                                                                         subThoroughfare: nil),
                                              coordinate: SSGeoCoordinate(latitude: 47.62, longitude: -122.35),
                                              centroidCoordinate: SSGeoCoordinate(latitude: 47.62, longitude: -122.35),
                                              searchString: nil)
        let secondAddress = SSDataContracts.AddressCacheRecord(key: "address-2",
                                               lastSelectedDate: nil,
                                               name: "Address 2",
                                               estimatedAddress: SSDataContracts.EstimatedAddressReadData(addressLine: "2 Main",
                                                                                          streetName: "Main",
                                                                                          subThoroughfare: nil),
                                               coordinate: SSGeoCoordinate(latitude: 47.63, longitude: -122.36),
                                               centroidCoordinate: SSGeoCoordinate(latitude: 47.63, longitude: -122.36),
                                               searchString: nil)
        try await StorageServiceRegistry.references.restoreCachedAddresses([firstAddress, secondAddress])
        XCTAssertEqual(store.restoredAddressCount, 2)
    }

    func testRouteParametersContextParityWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                                       spatialWrite: store,
                                       spatialMaintenanceWrite: store)

        let createdDate = Date(timeIntervalSince1970: 10_000)
        let lastUpdatedDate = Date(timeIntervalSince1970: 11_000)
        let lastSelectedDate = Date(timeIntervalSince1970: 12_000)

        let markerID = try await DataContractRegistry.spatialData.addReferenceEntity(location: GenericLocation(lat: 47.6205,
                                                                                                                lon: -122.3493),
                                                                                       nickname: "Route Parameter Marker",
                                                                                       estimatedAddress: "1 Main",
                                                                                       annotation: nil)
        var waypoint = RouteWaypoint()
        waypoint.index = 0
        waypoint.markerId = markerID

        var route = Route()
        route.id = "route-parameter-context"
        route.name = "Route Parameter Context"
        route.routeDescription = "Context parity route"
        route.waypoints = [waypoint]
        route.createdDate = createdDate
        route.lastUpdatedDate = lastUpdatedDate
        route.lastSelectedDate = lastSelectedDate

        try await DataContractRegistry.spatialData.addRoute(route)

        let backupParameters = await DataContractRegistry.spatialData.routeParameters(byKey: route.id, context: .backup)
        let shareParameters = await DataContractRegistry.spatialData.routeParameters(byKey: route.id, context: .share)

        XCTAssertEqual(backupParameters?.id, route.id)
        XCTAssertEqual(backupParameters?.createdDate, createdDate)
        XCTAssertEqual(backupParameters?.lastUpdatedDate, lastUpdatedDate)
        XCTAssertEqual(backupParameters?.lastSelectedDate, lastSelectedDate)

        XCTAssertEqual(shareParameters?.id, route.id)
        XCTAssertNil(shareParameters?.createdDate)
        XCTAssertNil(shareParameters?.lastUpdatedDate)
        XCTAssertNil(shareParameters?.lastSelectedDate)
    }

    func testReferenceLookupParityAcrossEntityKeyAndCoordinateReadsWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                                       spatialWrite: store,
                                       spatialMaintenanceWrite: store)

        let coordinate = SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493)
        let genericLocation = GenericLocation(coordinate: coordinate,
                                              name: "Lookup Place",
                                              address: "401 Pine St")
        let locationMarkerID = try await DataContractRegistry.spatialData.addReferenceEntity(location: genericLocation,
                                                                                                nickname: "Lookup Nick",
                                                                                                estimatedAddress: "401 Pine St",
                                                                                                annotation: "North Entrance")
        let entityKey = "lookup-entity-key"
        let entityKeyMarkerID = try await DataContractRegistry.spatialData.addReferenceEntity(entityKey: entityKey,
                                                                                                 nickname: "Entity Nick",
                                                                                                 estimatedAddress: "Entity Address",
                                                                                                 annotation: nil)

        let referenceByID = await DataContractRegistry.spatialData.referenceEntity(byID: locationMarkerID)
        let referenceByCoordinate = await DataContractRegistry.spatialData.referenceEntity(byCoordinate: coordinate)
        let referenceByGenericLocation = await DataContractRegistry.spatialData.referenceEntity(byGenericLocation: genericLocation)
        let markerByCoordinate = await DataContractRegistry.spatialData.markerParameters(byCoordinate: coordinate)
        let callout = await DataContractRegistry.spatialData.referenceCallout(byID: locationMarkerID)

        XCTAssertEqual(referenceByID?.id, locationMarkerID)
        XCTAssertEqual(referenceByCoordinate?.id, locationMarkerID)
        XCTAssertEqual(referenceByGenericLocation?.id, locationMarkerID)
        XCTAssertEqual(markerByCoordinate?.location.coordinate.latitude ?? -1, coordinate.latitude, accuracy: 0.000_001)
        XCTAssertEqual(markerByCoordinate?.location.coordinate.longitude ?? -1, coordinate.longitude, accuracy: 0.000_001)
        XCTAssertEqual(callout?.name, "Lookup Nick")
        XCTAssertEqual(callout?.superCategory, "undefined")

        let referenceByEntityKey = await DataContractRegistry.spatialData.referenceEntity(byEntityKey: entityKey)
        let markerByEntityKey = await DataContractRegistry.spatialData.markerParameters(byEntityKey: entityKey)
        let referenceMetadataByEntityKey = await DataContractRegistry.spatialData.referenceMetadata(byEntityKey: entityKey)
        let poiByEntityKey = await DataContractRegistry.spatialData.poi(byKey: entityKey)

        XCTAssertEqual(referenceByEntityKey?.id, entityKeyMarkerID)
        XCTAssertEqual(referenceMetadataByEntityKey?.id, entityKeyMarkerID)
        XCTAssertEqual(markerByEntityKey?.location.coordinate.latitude ?? -1, 0, accuracy: 0.000_001)
        XCTAssertEqual(markerByEntityKey?.location.coordinate.longitude ?? -1, 0, accuracy: 0.000_001)
        XCTAssertEqual(poiByEntityKey?.key, entityKey)
    }

    func testImportReferenceEntityFromCloudRoundTripsReadSurfacesWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                                       spatialWrite: store,
                                       spatialMaintenanceWrite: store)

        let importedEntityKey = "cloud-import-entity-key"
        let importedMarkerID = "cloud-import-marker-id"
        let importedCoordinate = SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493)
        let importedLastUpdatedDate = Date(timeIntervalSince1970: 20_000)
        let importStart = Date()

        let importedEntity = GenericLocation(coordinate: importedCoordinate,
                                             name: "Cloud Imported Name",
                                             address: "1 Cloud Way")
        importedEntity.key = importedEntityKey

        let markerParameters = MarkerParameters(
            id: importedMarkerID,
            nickname: "Cloud Nickname",
            annotation: "Cloud Annotation",
            estimatedAddress: "1 Cloud Way",
            lastUpdatedDate: importedLastUpdatedDate,
            location: LocationParameters(
                name: importedEntity.name,
                address: importedEntity.addressLine,
                coordinate: CoordinateParameters(
                    latitude: importedCoordinate.latitude,
                    longitude: importedCoordinate.longitude
                ),
                entity: nil
            )
        )

        try await DataContractRegistry.spatialData.importReferenceEntityFromCloud(markerParameters: markerParameters,
                                                                                              entity: importedEntity)
        let importEnd = Date()

        let importedReference = await DataContractRegistry.spatialData.referenceEntity(byID: importedMarkerID)
        let importedReferenceByEntityKey = await DataContractRegistry.spatialData.referenceEntity(byEntityKey: importedEntityKey)
        let importedMarkerParametersByID = await DataContractRegistry.spatialData.markerParameters(byID: importedMarkerID)
        let importedMarkerParametersByEntityKey = await DataContractRegistry.spatialData.markerParameters(byEntityKey: importedEntityKey)
        let importedMetadataByID = await DataContractRegistry.spatialData.referenceMetadata(byID: importedMarkerID)
        let importedMetadataByEntityKey = await DataContractRegistry.spatialData.referenceMetadata(byEntityKey: importedEntityKey)
        let importedCallout = await DataContractRegistry.spatialData.referenceCallout(byID: importedMarkerID)
        let importedPOI = await DataContractRegistry.spatialData.poi(byKey: importedEntityKey)

        XCTAssertEqual(importedReference?.id, importedMarkerID)
        XCTAssertEqual(importedReference?.entityKey, importedEntityKey)
        XCTAssertEqual(importedReference?.coordinate.latitude ?? 0, importedCoordinate.latitude, accuracy: 0.000_001)
        XCTAssertEqual(importedReference?.coordinate.longitude ?? 0, importedCoordinate.longitude, accuracy: 0.000_001)

        XCTAssertEqual(importedReferenceByEntityKey?.id, importedMarkerID)
        XCTAssertEqual(importedMarkerParametersByID?.location.coordinate.latitude ?? 0, importedCoordinate.latitude, accuracy: 0.000_001)
        XCTAssertEqual(importedMarkerParametersByID?.location.coordinate.longitude ?? 0, importedCoordinate.longitude, accuracy: 0.000_001)
        XCTAssertEqual(importedMarkerParametersByID?.location.name, "Cloud Nickname")
        XCTAssertEqual(importedMarkerParametersByEntityKey?.location.coordinate.latitude ?? 0, importedCoordinate.latitude, accuracy: 0.000_001)
        XCTAssertEqual(importedMarkerParametersByEntityKey?.location.coordinate.longitude ?? 0, importedCoordinate.longitude, accuracy: 0.000_001)

        XCTAssertEqual(importedMetadataByID?.id, importedMarkerID)
        XCTAssertEqual(importedMetadataByEntityKey?.id, importedMarkerID)
        XCTAssertGreaterThanOrEqual(importedMetadataByID?.lastUpdatedDate ?? .distantPast, importStart)
        XCTAssertLessThanOrEqual(importedMetadataByID?.lastUpdatedDate ?? .distantFuture, importEnd)

        XCTAssertEqual(importedCallout?.name, "Cloud Nickname")
        XCTAssertEqual(importedCallout?.superCategory, SuperCategory.places.rawValue)
        XCTAssertEqual(importedPOI?.key, importedEntityKey)
    }

    func testReferenceMetadataAndCalloutParityAcrossNicknameFallbackWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                                       spatialWrite: store,
                                       spatialMaintenanceWrite: store)

        let entityKey = "metadata-callout-entity-key"
        let markerID = try await DataContractRegistry.spatialData.addReferenceEntity(entityKey: entityKey,
                                                                                       nickname: nil,
                                                                                       estimatedAddress: "Fallback Address",
                                                                                       annotation: nil)

        let fallbackCallout = await DataContractRegistry.spatialData.referenceCallout(byID: markerID)
        let metadataByID = await DataContractRegistry.spatialData.referenceMetadata(byID: markerID)
        let metadataByEntityKey = await DataContractRegistry.spatialData.referenceMetadata(byEntityKey: entityKey)
        let markerByID = await DataContractRegistry.spatialData.markerParameters(byID: markerID)

        XCTAssertEqual(fallbackCallout?.name, "Fallback Address")
        XCTAssertEqual(fallbackCallout?.superCategory, SuperCategory.places.rawValue)
        XCTAssertEqual(metadataByID?.id, markerID)
        XCTAssertEqual(metadataByEntityKey?.id, markerID)
        XCTAssertEqual(markerByID?.location.name, "Fallback Address")

        try await DataContractRegistry.spatialData.updateReferenceEntity(id: markerID,
                                                                          location: nil,
                                                                          nickname: "Primary Nickname",
                                                                          estimatedAddress: nil,
                                                                          annotation: nil)

        let nicknameCallout = await DataContractRegistry.spatialData.referenceCallout(byID: markerID)
        let markerByIDAfterUpdate = await DataContractRegistry.spatialData.markerParameters(byID: markerID)
        XCTAssertEqual(nicknameCallout?.name, "Primary Nickname")
        XCTAssertEqual(markerByIDAfterUpdate?.location.name, "Primary Nickname")
    }

    func testEntityKeyUpsertCreatesFreshReferenceAfterTemporaryCleanupWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                                       spatialWrite: store,
                                       spatialMaintenanceWrite: store)

        let entityKey = "temp-cleanup-upsert-entity-key"
        let firstMarkerID = try await DataContractRegistry.spatialData.addReferenceEntity(entityKey: entityKey,
                                                                                            nickname: "Initial Marker",
                                                                                            estimatedAddress: "1 Main",
                                                                                            annotation: nil)

        store.setDestinationReferenceIDForTesting(firstMarkerID)
        try await DataContractRegistry.spatialData.removeReferenceEntity(id: firstMarkerID)
        let temporaryReference = await DataContractRegistry.spatialData.referenceEntity(byID: firstMarkerID)
        let temporaryReferenceByEntityKey = await DataContractRegistry.spatialData.referenceEntity(byEntityKey: entityKey)
        XCTAssertTrue(temporaryReference?.isTemp ?? false)
        XCTAssertEqual(temporaryReferenceByEntityKey?.id, firstMarkerID)

        try await store.removeAllTemporaryReferenceEntities()
        let removedReferenceByID = await DataContractRegistry.spatialData.referenceEntity(byID: firstMarkerID)
        let removedReferenceByEntityKey = await DataContractRegistry.spatialData.referenceEntity(byEntityKey: entityKey)
        let removedPOI = await DataContractRegistry.spatialData.poi(byKey: entityKey)
        XCTAssertNil(removedReferenceByID)
        XCTAssertNil(removedReferenceByEntityKey)
        XCTAssertNil(removedPOI)

        let recreatedMarkerID = try await DataContractRegistry.spatialData.addReferenceEntity(entityKey: entityKey,
                                                                                                nickname: "Recreated Marker",
                                                                                                estimatedAddress: "2 Main",
                                                                                                annotation: nil)

        let recreatedReference = await DataContractRegistry.spatialData.referenceEntity(byID: recreatedMarkerID)
        let recreatedReferenceByEntityKey = await DataContractRegistry.spatialData.referenceEntity(byEntityKey: entityKey)
        let recreatedCallout = await DataContractRegistry.spatialData.referenceCallout(byID: recreatedMarkerID)
        let recreatedMetadataByEntityKey = await DataContractRegistry.spatialData.referenceMetadata(byEntityKey: entityKey)

        XCTAssertNotEqual(recreatedMarkerID, firstMarkerID)
        XCTAssertEqual(recreatedReference?.id, recreatedMarkerID)
        XCTAssertEqual(recreatedReference?.entityKey, entityKey)
        XCTAssertEqual(recreatedReferenceByEntityKey?.id, recreatedMarkerID)
        XCTAssertEqual(recreatedCallout?.name, "Recreated Marker")
        XCTAssertEqual(recreatedMetadataByEntityKey?.id, recreatedMarkerID)
        let staleReferenceByOldID = await DataContractRegistry.spatialData.referenceEntity(byID: firstMarkerID)
        XCTAssertNil(staleReferenceByOldID)
    }

    func testClearNewReferenceEntitiesAndRoutesClearsRouteFlagsAndRetainsReferenceReadsWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                                       spatialWrite: store,
                                       spatialMaintenanceWrite: store)

        var route = Route()
        route.id = "clear-new-route"
        route.name = "Clear New Route"
        route.isNew = true
        try await DataContractRegistry.spatialData.addRoute(route)

        let entityKey = "clear-new-entity-key"
        let referenceID = try await DataContractRegistry.spatialData.addReferenceEntity(entityKey: entityKey,
                                                                                          nickname: "Marker Before Clear",
                                                                                          estimatedAddress: "1 Main",
                                                                                          annotation: nil)

        try await DataContractRegistry.spatialData.clearNewReferenceEntitiesAndRoutes()

        let clearedRoute = await DataContractRegistry.spatialData.route(byKey: route.id)
        let retainedReference = await DataContractRegistry.spatialData.referenceEntity(byID: referenceID)
        let retainedReferenceByEntityKey = await DataContractRegistry.spatialData.referenceEntity(byEntityKey: entityKey)

        XCTAssertEqual(clearedRoute?.id, route.id)
        XCTAssertEqual(clearedRoute?.isNew, false)
        XCTAssertEqual(retainedReference?.id, referenceID)
        XCTAssertEqual(retainedReferenceByEntityKey?.id, referenceID)
    }

    func testCleanCorruptReferenceEntitiesRemovesInvalidEntityKeyLookupsWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                                       spatialWrite: store,
                                       spatialMaintenanceWrite: store)

        let validEntityKey = "clean-valid-entity-key"
        let validReferenceID = try await DataContractRegistry.spatialData.addReferenceEntity(entityKey: validEntityKey,
                                                                                               nickname: "Valid Marker",
                                                                                               estimatedAddress: "2 Main",
                                                                                               annotation: nil)
        try await DataContractRegistry.spatialData.updateReferenceEntity(id: validReferenceID,
                                                                          location: SSGeoCoordinate(latitude: 47.6205,
                                                                                                    longitude: -122.3493),
                                                                          nickname: nil,
                                                                          estimatedAddress: nil,
                                                                          annotation: nil)

        let corruptEntityKey = "clean-corrupt-entity-key"
        let corruptReferenceID = try await DataContractRegistry.spatialData.addReferenceEntity(entityKey: corruptEntityKey,
                                                                                                 nickname: nil,
                                                                                                 estimatedAddress: nil,
                                                                                                 annotation: nil)
        try await DataContractRegistry.spatialData.updateReferenceEntity(id: corruptReferenceID,
                                                                          location: SSGeoCoordinate(latitude: 120,
                                                                                                    longitude: 220),
                                                                          nickname: nil,
                                                                          estimatedAddress: nil,
                                                                          annotation: nil)
        var corruptWaypoint = RouteWaypoint()
        corruptWaypoint.index = 0
        corruptWaypoint.markerId = corruptReferenceID
        var validWaypoint = RouteWaypoint()
        validWaypoint.index = 1
        validWaypoint.markerId = validReferenceID
        var route = Route()
        route.id = "clean-corrupt-route"
        route.name = "Clean Corrupt Route"
        route.waypoints = [corruptWaypoint, validWaypoint]
        try await DataContractRegistry.spatialData.addRoute(route)

        let corruptReferenceByEntityKeyBeforeClean = await DataContractRegistry.spatialData.referenceEntity(byEntityKey: corruptEntityKey)
        let corruptPOIBeforeClean = await DataContractRegistry.spatialData.poi(byKey: corruptEntityKey)
        XCTAssertEqual(corruptReferenceByEntityKeyBeforeClean?.id, corruptReferenceID)
        XCTAssertEqual(corruptPOIBeforeClean?.key, corruptEntityKey)

        try await DataContractRegistry.spatialData.cleanCorruptReferenceEntities()

        let validReference = await DataContractRegistry.spatialData.referenceEntity(byID: validReferenceID)
        let validReferenceByEntityKey = await DataContractRegistry.spatialData.referenceEntity(byEntityKey: validEntityKey)
        let validPOI = await DataContractRegistry.spatialData.poi(byKey: validEntityKey)
        let removedReference = await DataContractRegistry.spatialData.referenceEntity(byID: corruptReferenceID)
        let removedReferenceByEntityKey = await DataContractRegistry.spatialData.referenceEntity(byEntityKey: corruptEntityKey)
        let removedPOI = await DataContractRegistry.spatialData.poi(byKey: corruptEntityKey)
        let updatedRoute = await DataContractRegistry.spatialData.route(byKey: route.id)

        XCTAssertEqual(validReference?.id, validReferenceID)
        XCTAssertEqual(validReferenceByEntityKey?.id, validReferenceID)
        XCTAssertEqual(validPOI?.key, validEntityKey)
        XCTAssertNil(removedReference)
        XCTAssertNil(removedReferenceByEntityKey)
        XCTAssertNil(removedPOI)
        XCTAssertEqual(updatedRoute?.waypoints.ordered.count, 1)
        XCTAssertEqual(updatedRoute?.waypoints.ordered.first?.markerId, validReferenceID)
        XCTAssertEqual(updatedRoute?.waypoints.ordered.first?.index, 0)
    }

    func testRemoveAllMaintenanceFlowsClearReferencesThenRoutesWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                                       spatialWrite: store,
                                       spatialMaintenanceWrite: store)

        let entityKey = "remove-all-entity-key"
        let entityKeyReferenceID = try await DataContractRegistry.spatialData.addReferenceEntity(entityKey: entityKey,
                                                                                                   nickname: "Entity Marker",
                                                                                                   estimatedAddress: "10 Main",
                                                                                                   annotation: nil)
        let locationReferenceID = try await DataContractRegistry.spatialData.addReferenceEntity(location: GenericLocation(lat: 47.62,
                                                                                                                         lon: -122.35),
                                                                                                  nickname: "Location Marker",
                                                                                                  estimatedAddress: "11 Main",
                                                                                                  annotation: nil)

        var waypoint = RouteWaypoint()
        waypoint.index = 0
        waypoint.markerId = entityKeyReferenceID
        var route = Route()
        route.id = "remove-all-route"
        route.name = "Remove All Route"
        route.waypoints = [waypoint]
        try await DataContractRegistry.spatialData.addRoute(route)

        let routeBeforeReferenceClear = await DataContractRegistry.spatialData.route(byKey: route.id)
        let entityKeyReferenceBeforeClear = await DataContractRegistry.spatialData.referenceEntity(byID: entityKeyReferenceID)
        let locationReferenceBeforeClear = await DataContractRegistry.spatialData.referenceEntity(byID: locationReferenceID)
        let entityPOIBeforeClear = await DataContractRegistry.spatialData.poi(byKey: entityKey)
        XCTAssertNotNil(routeBeforeReferenceClear)
        XCTAssertNotNil(entityKeyReferenceBeforeClear)
        XCTAssertNotNil(locationReferenceBeforeClear)
        XCTAssertNotNil(entityPOIBeforeClear)

        try await DataContractRegistry.spatialData.removeAllReferenceEntities()

        let routeAfterReferenceClear = await DataContractRegistry.spatialData.route(byKey: route.id)
        let entityKeyReferenceAfterClear = await DataContractRegistry.spatialData.referenceEntity(byID: entityKeyReferenceID)
        let locationReferenceAfterClear = await DataContractRegistry.spatialData.referenceEntity(byID: locationReferenceID)
        let entityKeyReferenceByEntityAfterClear = await DataContractRegistry.spatialData.referenceEntity(byEntityKey: entityKey)
        let entityPOIAfterClear = await DataContractRegistry.spatialData.poi(byKey: entityKey)
        XCTAssertNotNil(routeAfterReferenceClear)
        XCTAssertNil(entityKeyReferenceAfterClear)
        XCTAssertNil(locationReferenceAfterClear)
        XCTAssertNil(entityKeyReferenceByEntityAfterClear)
        XCTAssertNil(entityPOIAfterClear)

        try await DataContractRegistry.spatialData.removeAllRoutes()

        let routesAfterRouteClear = await DataContractRegistry.spatialData.routes()
        let removedRouteAfterRouteClear = await DataContractRegistry.spatialData.route(byKey: route.id)
        XCTAssertTrue(routesAfterRouteClear.isEmpty)
        XCTAssertNil(removedRouteAfterRouteClear)
    }

    func testRemoveReferenceEntityRemovesRouteWaypointAndReindexesWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                                       spatialWrite: store,
                                       spatialMaintenanceWrite: store)

        let firstLocation = GenericLocation(lat: 47.6205, lon: -122.3493)
        let secondLocation = GenericLocation(lat: 47.6301, lon: -122.3402)
        let firstReferenceID = try await DataContractRegistry.spatialData.addReferenceEntity(location: firstLocation,
                                                                                               nickname: "First",
                                                                                               estimatedAddress: "1 Main",
                                                                                               annotation: nil)
        let secondReferenceID = try await DataContractRegistry.spatialData.addReferenceEntity(location: secondLocation,
                                                                                                nickname: "Second",
                                                                                                estimatedAddress: "2 Main",
                                                                                                annotation: nil)

        var firstWaypoint = RouteWaypoint()
        firstWaypoint.index = 0
        firstWaypoint.markerId = firstReferenceID
        var secondWaypoint = RouteWaypoint()
        secondWaypoint.index = 1
        secondWaypoint.markerId = secondReferenceID
        var route = Route()
        route.id = "remove-reference-route"
        route.name = "Remove Reference Route"
        route.waypoints = [firstWaypoint, secondWaypoint]
        try await DataContractRegistry.spatialData.addRoute(route)

        try await DataContractRegistry.spatialData.removeReferenceEntity(id: firstReferenceID)

        let updatedRoute = await DataContractRegistry.spatialData.route(byKey: route.id)
        XCTAssertEqual(updatedRoute?.waypoints.ordered.count, 1)
        XCTAssertEqual(updatedRoute?.waypoints.ordered.first?.markerId, secondReferenceID)
        XCTAssertEqual(updatedRoute?.waypoints.ordered.first?.index, 0)
        XCTAssertEqual(updatedRoute?.firstWaypointLatitude ?? 0, secondLocation.location.coordinate.latitude, accuracy: 0.000_001)
        XCTAssertEqual(updatedRoute?.firstWaypointLongitude ?? 0, secondLocation.location.coordinate.longitude, accuracy: 0.000_001)
    }

    func testUpdateReferenceEntityLocationRefreshesOnlyFirstWaypointRoutesWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                                       spatialWrite: store,
                                       spatialMaintenanceWrite: store)

        let firstMarkerLocation = GenericLocation(lat: 47.6205, lon: -122.3493)
        let secondMarkerLocation = GenericLocation(lat: 47.6301, lon: -122.3402)
        let firstMarkerID = try await DataContractRegistry.spatialData.addReferenceEntity(location: firstMarkerLocation,
                                                                                            nickname: "First Marker",
                                                                                            estimatedAddress: "1 Main",
                                                                                            annotation: nil)
        let secondMarkerID = try await DataContractRegistry.spatialData.addReferenceEntity(location: secondMarkerLocation,
                                                                                             nickname: "Second Marker",
                                                                                             estimatedAddress: "2 Main",
                                                                                             annotation: nil)

        var firstWaypoint = RouteWaypoint()
        firstWaypoint.index = 0
        firstWaypoint.markerId = firstMarkerID
        var secondWaypoint = RouteWaypoint()
        secondWaypoint.index = 1
        secondWaypoint.markerId = secondMarkerID
        var firstMarkerRoute = Route()
        firstMarkerRoute.id = "update-reference-first-route"
        firstMarkerRoute.name = "Update Reference First Route"
        firstMarkerRoute.waypoints = [firstWaypoint, secondWaypoint]
        firstMarkerRoute.lastUpdatedDate = Date(timeIntervalSince1970: 100)
        try await DataContractRegistry.spatialData.addRoute(firstMarkerRoute)

        var secondFirstWaypoint = RouteWaypoint()
        secondFirstWaypoint.index = 0
        secondFirstWaypoint.markerId = secondMarkerID
        var firstSecondWaypoint = RouteWaypoint()
        firstSecondWaypoint.index = 1
        firstSecondWaypoint.markerId = firstMarkerID
        var secondMarkerRoute = Route()
        secondMarkerRoute.id = "update-reference-second-route"
        secondMarkerRoute.name = "Update Reference Second Route"
        secondMarkerRoute.waypoints = [secondFirstWaypoint, firstSecondWaypoint]
        secondMarkerRoute.lastUpdatedDate = Date(timeIntervalSince1970: 200)
        try await DataContractRegistry.spatialData.addRoute(secondMarkerRoute)

        let updatedCoordinate = SSGeoCoordinate(latitude: 48.0001, longitude: -123.0002)
        let locationUpdateStart = Date()
        try await DataContractRegistry.spatialData.updateReferenceEntity(id: firstMarkerID,
                                                                          location: updatedCoordinate,
                                                                          nickname: nil,
                                                                          estimatedAddress: nil,
                                                                          annotation: nil)
        let locationUpdateEnd = Date()

        let refreshedFirstMarkerRoute = await DataContractRegistry.spatialData.route(byKey: firstMarkerRoute.id)
        let retainedSecondMarkerRoute = await DataContractRegistry.spatialData.route(byKey: secondMarkerRoute.id)

        XCTAssertEqual(refreshedFirstMarkerRoute?.firstWaypointLatitude ?? 0, updatedCoordinate.latitude, accuracy: 0.000_001)
        XCTAssertEqual(refreshedFirstMarkerRoute?.firstWaypointLongitude ?? 0, updatedCoordinate.longitude, accuracy: 0.000_001)
        XCTAssertEqual(refreshedFirstMarkerRoute?.waypoints.ordered.first?.markerId, firstMarkerID)
        XCTAssertGreaterThanOrEqual(refreshedFirstMarkerRoute?.lastUpdatedDate ?? .distantPast, locationUpdateStart)
        XCTAssertLessThanOrEqual(refreshedFirstMarkerRoute?.lastUpdatedDate ?? .distantFuture, locationUpdateEnd)

        XCTAssertEqual(retainedSecondMarkerRoute?.firstWaypointLatitude ?? 0, secondMarkerLocation.location.coordinate.latitude, accuracy: 0.000_001)
        XCTAssertEqual(retainedSecondMarkerRoute?.firstWaypointLongitude ?? 0, secondMarkerLocation.location.coordinate.longitude, accuracy: 0.000_001)
        XCTAssertEqual(retainedSecondMarkerRoute?.waypoints.ordered.first?.markerId, secondMarkerID)
    }

    func testRemoveReferenceEntityForDestinationMarksTemporaryWithoutRemovingRouteWaypointWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                                       spatialWrite: store,
                                       spatialMaintenanceWrite: store)

        let firstMarkerLocation = GenericLocation(lat: 47.6205, lon: -122.3493)
        let secondMarkerLocation = GenericLocation(lat: 47.6301, lon: -122.3402)
        let destinationReferenceID = try await DataContractRegistry.spatialData.addReferenceEntity(entityKey: "destination-marker-key",
                                                                                                     nickname: "Destination Marker",
                                                                                                     estimatedAddress: "1 Main",
                                                                                                     annotation: nil)
        try await DataContractRegistry.spatialData.updateReferenceEntity(id: destinationReferenceID,
                                                                          location: makeSSGeoCoordinate(firstMarkerLocation.location.coordinate),
                                                                          nickname: nil,
                                                                          estimatedAddress: nil,
                                                                          annotation: nil)
        let secondReferenceID = try await DataContractRegistry.spatialData.addReferenceEntity(location: secondMarkerLocation,
                                                                                                nickname: "Second Marker",
                                                                                                estimatedAddress: "2 Main",
                                                                                                annotation: nil)

        var firstWaypoint = RouteWaypoint()
        firstWaypoint.index = 0
        firstWaypoint.markerId = destinationReferenceID
        var secondWaypoint = RouteWaypoint()
        secondWaypoint.index = 1
        secondWaypoint.markerId = secondReferenceID
        var route = Route()
        route.id = "destination-remove-route"
        route.name = "Destination Remove Route"
        route.waypoints = [firstWaypoint, secondWaypoint]
        route.lastUpdatedDate = Date(timeIntervalSince1970: 300)
        try await DataContractRegistry.spatialData.addRoute(route)

        store.setDestinationReferenceIDForTesting(destinationReferenceID)
        try await DataContractRegistry.spatialData.removeReferenceEntity(id: destinationReferenceID)

        let retainedReference = await DataContractRegistry.spatialData.referenceEntity(byID: destinationReferenceID)
        let retainedReferenceByEntityKey = await DataContractRegistry.spatialData.referenceEntity(byEntityKey: "destination-marker-key")
        let retainedPOI = await DataContractRegistry.spatialData.poi(byKey: "destination-marker-key")
        let retainedRoute = await DataContractRegistry.spatialData.route(byKey: route.id)

        XCTAssertEqual(retainedReference?.id, destinationReferenceID)
        XCTAssertTrue(retainedReference?.isTemp ?? false)
        XCTAssertEqual(retainedReferenceByEntityKey?.id, destinationReferenceID)
        XCTAssertEqual(retainedPOI?.key, "destination-marker-key")
        XCTAssertEqual(retainedRoute?.waypoints.ordered.count, 2)
        XCTAssertEqual(retainedRoute?.waypoints.ordered.first?.markerId, destinationReferenceID)
        XCTAssertEqual(retainedRoute?.firstWaypointLatitude ?? 0, firstMarkerLocation.location.coordinate.latitude, accuracy: 0.000_001)
        XCTAssertEqual(retainedRoute?.firstWaypointLongitude ?? 0, firstMarkerLocation.location.coordinate.longitude, accuracy: 0.000_001)
    }

    func testRemoveAllTemporaryReferenceEntitiesRemovesTempMarkersAndRetainsRoutesWithoutRealmPersistence() async throws {
        let store = InMemorySpatialContractStore()
        configureSpatialData(spatialRead: store,
                                       spatialWrite: store,
                                       spatialMaintenanceWrite: store)

        let destinationCoordinate = SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493)
        let destinationReferenceID = try await DataContractRegistry.spatialData.addReferenceEntity(entityKey: "temp-destination-key",
                                                                                                     nickname: "Temporary Destination",
                                                                                                     estimatedAddress: "1 Main",
                                                                                                     annotation: nil)
        try await DataContractRegistry.spatialData.updateReferenceEntity(id: destinationReferenceID,
                                                                          location: destinationCoordinate,
                                                                          nickname: nil,
                                                                          estimatedAddress: nil,
                                                                          annotation: nil)
        let persistentReferenceID = try await DataContractRegistry.spatialData.addReferenceEntity(location: GenericLocation(lat: 47.6301,
                                                                                                                       lon: -122.3402),
                                                                                                    nickname: "Persistent Marker",
                                                                                                    estimatedAddress: "2 Main",
                                                                                                    annotation: nil)

        var destinationWaypoint = RouteWaypoint()
        destinationWaypoint.index = 0
        destinationWaypoint.markerId = destinationReferenceID
        var persistentWaypoint = RouteWaypoint()
        persistentWaypoint.index = 1
        persistentWaypoint.markerId = persistentReferenceID
        var route = Route()
        route.id = "temp-destination-cleanup-route"
        route.name = "Temp Destination Cleanup Route"
        route.waypoints = [destinationWaypoint, persistentWaypoint]
        try await DataContractRegistry.spatialData.addRoute(route)

        store.setDestinationReferenceIDForTesting(destinationReferenceID)
        try await DataContractRegistry.spatialData.removeReferenceEntity(id: destinationReferenceID)
        try await store.removeAllTemporaryReferenceEntities()

        let removedTemporaryReference = await DataContractRegistry.spatialData.referenceEntity(byID: destinationReferenceID)
        let removedTemporaryReferenceByEntityKey = await DataContractRegistry.spatialData.referenceEntity(byEntityKey: "temp-destination-key")
        let removedTemporaryPOI = await DataContractRegistry.spatialData.poi(byKey: "temp-destination-key")
        let retainedPersistentReference = await DataContractRegistry.spatialData.referenceEntity(byID: persistentReferenceID)
        let retainedRoute = await DataContractRegistry.spatialData.route(byKey: route.id)
        let shareParameters = await DataContractRegistry.spatialData.routeParameters(byKey: route.id, context: .share)
        let backupParameters = await DataContractRegistry.spatialData.routeParameters(byKey: route.id, context: .backup)

        XCTAssertNil(removedTemporaryReference)
        XCTAssertNil(removedTemporaryReferenceByEntityKey)
        XCTAssertNil(removedTemporaryPOI)
        XCTAssertEqual(retainedPersistentReference?.id, persistentReferenceID)
        XCTAssertEqual(retainedRoute?.waypoints.ordered.count, 2)
        XCTAssertEqual(retainedRoute?.waypoints.ordered.first?.markerId, destinationReferenceID)
        XCTAssertEqual(retainedRoute?.firstWaypointLatitude ?? 0, destinationCoordinate.latitude, accuracy: 0.000_001)
        XCTAssertEqual(retainedRoute?.firstWaypointLongitude ?? 0, destinationCoordinate.longitude, accuracy: 0.000_001)
        XCTAssertNil(shareParameters)
        XCTAssertEqual(backupParameters?.id, route.id)
    }
}
