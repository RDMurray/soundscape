// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataContracts
import SSGeo
import SSDataDomain
import Testing

@testable import SoundscapeIOSData

struct StorageServicesTests {
    @Test
    @MainActor
    func routeServiceSortsRoutesByDistance() async {
        let spatialData = MockSpatialData()
        spatialData.routesToReturn = [
            makeRoute(id: "route-far", name: "Far", markerID: "marker-far"),
            makeRoute(id: "route-near", name: "Near", markerID: "marker-near"),
        ]
        spatialData.distanceByMarkerID = [
            "marker-far": 80,
            "marker-near": 20,
        ]
        let service = ContractBackedRouteStorageService(
            spatialRead: spatialData,
            spatialWrite: spatialData,
            spatialMaintenanceWrite: spatialData
        )

        let ids = await service.routeIDs(sortedBy: StorageListSortOrder.distance,
                                         userLocation: SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 47.6205,
                                                                                                  longitude: -122.3493)))

        #expect(ids == ["route-near", "route-far"])
    }

    @Test
    @MainActor
    func routeServiceImportsRouteWhilePreservingExistingMetadata() async throws {
        let spatialData = MockSpatialData()
        let importedRoute = Route(id: "route-1",
                                  name: "Original",
                                  routeDescription: "Original description",
                                  waypoints: [RouteWaypoint(index: 0, markerId: "old-marker", importedReferenceEntity: nil)],
                                  firstWaypointLatitude: 1.0,
                                  firstWaypointLongitude: 2.0,
                                  isNew: false,
                                  createdDate: Date(timeIntervalSince1970: 10),
                                  lastUpdatedDate: Date(timeIntervalSince1970: 20),
                                  lastSelectedDate: Date(timeIntervalSince1970: 30),
                                  reversedRouteId: "reverse-id")
        let request = RoutePersistenceRequest(
            name: "Updated",
            routeDescription: "Updated description",
            waypoints: [RouteWaypoint(index: 0, markerId: "new-marker", importedReferenceEntity: nil)],
            firstWaypointCoordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493)
        )
        let service = ContractBackedRouteStorageService(
            spatialRead: spatialData,
            spatialWrite: spatialData,
            spatialMaintenanceWrite: spatialData
        )

        try await service.importRoute(importedRoute, with: request)

        let persistedRoute = try #require(spatialData.addedRoutes.last)
        #expect(persistedRoute.id == "route-1")
        #expect(persistedRoute.name == "Updated")
        #expect(persistedRoute.routeDescription == "Updated description")
        #expect(persistedRoute.waypoints.map(\.markerId) == ["new-marker"])
        #expect(persistedRoute.firstWaypointLatitude == 47.6205)
        #expect(persistedRoute.firstWaypointLongitude == -122.3493)
        #expect(persistedRoute.createdDate == importedRoute.createdDate)
        #expect(persistedRoute.reversedRouteId == "reverse-id")
    }

    @Test
    @MainActor
    func routeServiceBuildsParametersAndTracksBackupMaintenanceOperations() async throws {
        let spatialData = MockSpatialData()
        let route = makeRoute(id: "route-1", name: "Commute", markerID: "marker-1")
        let marker = MarkerParameters(id: "marker-1",
                                      nickname: "Marker",
                                      annotation: nil,
                                      estimatedAddress: nil,
                                      lastUpdatedDate: nil,
                                      location: .init(name: "Space Needle",
                                                      address: nil,
                                                      coordinate: .init(latitude: 47.6205, longitude: -122.3493),
                                                      entity: nil))
        let metadata = RouteReadMetadata(id: "route-1", lastUpdatedDate: Date(timeIntervalSince1970: 10))
        let backupParameters = RouteParameters(id: "route-1",
                                               name: "Commute",
                                               routeDescription: nil,
                                               waypoints: [RouteWaypointParameters(index: 0, markerId: "marker-1", marker: nil)],
                                               createdDate: nil,
                                               lastUpdatedDate: nil,
                                               lastSelectedDate: nil)
        let service = ContractBackedRouteStorageService(
            spatialRead: spatialData,
            spatialWrite: spatialData,
            spatialMaintenanceWrite: spatialData
        )

        spatialData.routesByKey["route-1"] = route
        spatialData.markerParametersByID["marker-1"] = marker
        spatialData.referenceEntitiesByID["marker-1"] = ReferenceEntity(id: "marker-1",
                                                                         entityKey: nil,
                                                                         lastUpdatedDate: nil,
                                                                         lastSelectedDate: nil,
                                                                         isNew: false,
                                                                         isTemp: false,
                                                                         coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493),
                                                                         nickname: "Marker",
                                                                         estimatedAddress: nil,
                                                                         annotation: nil)
        spatialData.routeMetadataByKey["route-1"] = metadata
        spatialData.routeParametersForBackupValue = [backupParameters]

        let generatedParameters = await service.routeParameters(for: route, context: .share)
        let fetchedMetadata = await service.routeMetadata(byID: "route-1")
        let fetchedBackup = await service.routeParametersForBackup()
        let firstWaypointCoordinate = await service.firstWaypointCoordinate(for: [
            RouteWaypointParameters(index: 0, markerId: "marker-1", marker: nil),
        ])

        try await service.markRouteSelected(id: "route-1")
        try await service.importRouteFromCloud(route)

        #expect(generatedParameters?.id == "route-1")
        #expect(generatedParameters?.waypoints.first?.marker?.id == "marker-1")
        #expect(fetchedMetadata?.id == "route-1")
        #expect(fetchedBackup.map(\.id) == ["route-1"])
        #expect(firstWaypointCoordinate?.latitude == 47.6205)
        #expect(firstWaypointCoordinate?.longitude == -122.3493)
        #expect(spatialData.markedRouteIDs == ["route-1"])
        #expect(spatialData.importedRoutes.map(\.id) == ["route-1"])
    }

    @Test
    @MainActor
    func referenceServiceReadsRouteNamesAndDispatchesLocationAdds() async throws {
        let spatialData = MockSpatialData()
        spatialData.routesContainingByMarkerID = [
            "marker-1": [
                makeRoute(id: "route-a", name: "Route A", markerID: "marker-1"),
                makeRoute(id: "route-b", name: "Route B", markerID: "marker-1"),
            ],
        ]
        let location = GenericLocation(lat: 47.6205, lon: -122.3493, name: "Space Needle")
        let service = ContractBackedReferenceStorageService(
            spatialRead: spatialData,
            spatialWrite: spatialData,
            spatialMaintenanceWrite: spatialData,
            cachedAddressRecords: {
                await spatialData.cachedAddressRecords()
            },
            restoreCachedAddresses: { addresses in
                try await spatialData.restoreCachedAddresses(addresses)
            }
        )
        let marker = MarkerParameters(id: "marker-1",
                                      nickname: "Saved Place",
                                      annotation: nil,
                                      estimatedAddress: "Seattle",
                                      lastUpdatedDate: nil,
                                      location: .init(name: "Space Needle",
                                                      address: nil,
                                                      coordinate: .init(latitude: 47.6205, longitude: -122.3493),
                                                      entity: nil))

        spatialData.markerParametersByID["marker-1"] = marker
        spatialData.markerParametersByCoordinate[coordinateKey(latitude: 47.6205, longitude: -122.3493)] = marker

        let routeNames = await service.routeNames(containingMarkerID: "marker-1")
        let fetchedMarker = await service.markerParameters(byID: "marker-1")
        let fetchedLocationMarker = await service.markerParameters(for: location)
        let markerID = try await service.addReferenceEntity(location: location,
                                                            nickname: "Saved Place",
                                                            estimatedAddress: "Seattle",
                                                            annotation: "Test note")

        #expect(routeNames == ["Route A", "Route B"])
        #expect(fetchedMarker?.id == "marker-1")
        #expect(fetchedLocationMarker?.id == "marker-1")
        #expect(markerID == "reference-1")
        #expect(spatialData.addedReferenceLocations.count == 1)
        #expect(spatialData.addedReferenceLocations.first?.latitude == 47.6205)
    }

    @Test
    @MainActor
    func referenceServiceDispatchesMaintenanceAndTemporaryReferenceOperations() async throws {
        let spatialData = MockSpatialData()
        let location = GenericLocation(lat: 47.6205, lon: -122.3493, name: "Space Needle")
        let marker = MarkerParameters(id: "reference-1",
                                      nickname: "Saved Place",
                                      annotation: nil,
                                      estimatedAddress: nil,
                                      lastUpdatedDate: nil,
                                      location: .init(name: "Space Needle",
                                                      address: nil,
                                                      coordinate: .init(latitude: 47.6205, longitude: -122.3493),
                                                      entity: nil))
        let metadata = ReferenceReadMetadata(id: "reference-1", lastUpdatedDate: Date(timeIntervalSince1970: 10))
        let cachedAddress = AddressCacheRecord(
            key: "address-1",
            lastSelectedDate: nil,
            name: "Space Needle",
            estimatedAddress: nil,
            coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493),
            centroidCoordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493),
            searchString: "Space Needle"
        )
        let entity = GenericLocation(lat: 47.6205, lon: -122.3493, name: "Imported")
        let service = ContractBackedReferenceStorageService(
            spatialRead: spatialData,
            spatialWrite: spatialData,
            spatialMaintenanceWrite: spatialData,
            cachedAddressRecords: {
                await spatialData.cachedAddressRecords()
            },
            restoreCachedAddresses: { addresses in
                try await spatialData.restoreCachedAddresses(addresses)
            }
        )

        spatialData.referenceMetadataByID["reference-1"] = metadata
        spatialData.markerParametersForBackupValue = [marker]
        spatialData.cachedAddressRecordsValue = [cachedAddress]

        let fetchedMetadata = await service.referenceMetadata(byID: "reference-1")
        let fetchedBackup = await service.markerParametersForBackup()
        let fetchedAddresses = await service.cachedAddressRecords()
        let temporaryEntityID = try await service.addTemporaryReferenceEntity(entityKey: "poi-1",
                                                                              estimatedAddress: "Seattle")
        let temporaryLocationID = try await service.addTemporaryReferenceEntity(location: location,
                                                                                nickname: "Temp",
                                                                                estimatedAddress: "Seattle")
        try await service.markReferenceEntitySelected(id: "reference-1")
        try await service.setReferenceEntityTemporary(id: "reference-1", temporary: true)
        try await service.importReferenceEntityFromCloud(markerParameters: marker, entity: entity)
        try await service.removeTemporaryReferenceEntities()
        try await service.removeAllReferenceEntities()
        try await service.restoreCachedAddresses([cachedAddress])
        try await service.cleanCorruptReferenceEntities()
        try await service.clearNewReferenceEntitiesAndRoutes()

        #expect(fetchedMetadata?.id == "reference-1")
        #expect(fetchedBackup.map(\.id) == ["reference-1"])
        #expect(fetchedAddresses.map(\.coordinate.latitude) == [47.6205])
        #expect(temporaryEntityID == "temp-entity")
        #expect(temporaryLocationID == "temp-location")
        #expect(spatialData.markedReferenceIDs == ["reference-1"])
        #expect(spatialData.temporarilyFlaggedReferenceIDs == ["reference-1"])
        #expect(spatialData.importedReferenceEntityIDs == ["reference-1"])
        #expect(spatialData.didRemoveTemporaryReferenceEntities)
        #expect(spatialData.didRemoveAllReferenceEntities)
        #expect(spatialData.restoredCachedAddresses.map(\.coordinate.latitude) == [47.6205])
        #expect(spatialData.didCleanCorruptReferenceEntities)
        #expect(spatialData.didClearNewReferenceEntitiesAndRoutes)
    }

    @Test
    @MainActor
    func routeServiceDispatchesRemoveAllRoutes() async throws {
        let spatialData = MockSpatialData()
        let service = ContractBackedRouteStorageService(
            spatialRead: spatialData,
            spatialWrite: spatialData,
            spatialMaintenanceWrite: spatialData
        )

        try await service.removeAllRoutes()

        #expect(spatialData.didRemoveAllRoutes)
    }

    @Test
    @MainActor
    func pointOfInterestServiceReadsAndDispatchesSelectionOperations() async throws {
        let spatialData = MockSpatialData()
        let poi = GenericLocation(lat: 47.6205, lon: -122.3493, name: "Space Needle")
        let estimatedAddress = EstimatedAddressReadData(addressLine: "400 Broad St",
                                                        streetName: "Broad St",
                                                        subThoroughfare: "400")
        let service = ContractBackedPointOfInterestStorageService(
            spatialRead: spatialData,
            spatialWrite: spatialData,
            estimatedAddressResolver: { location in
                await spatialData.estimatedAddress(near: location)
            },
            materializePointOfInterest: { location in
                try await spatialData.materializePointOfInterest(from: location)
            }
        )
        let locationParameters = LocationParameters(name: "Imported Place",
                                                    address: "Seattle",
                                                    coordinate: CoordinateParameters(latitude: 47.6205, longitude: -122.3493),
                                                    entity: nil)

        spatialData.pointsOfInterestByKey["poi-1"] = poi
        spatialData.recentlySelectedPOIsValue = [poi]
        spatialData.estimatedAddressByCoordinate[coordinateKey(latitude: 47.6205, longitude: -122.3493)] = estimatedAddress

        let fetchedPOI = await service.pointOfInterest(byKey: "poi-1")
        let fetchedSelections = await service.recentlySelectedPointsOfInterest()
        let fetchedAddress = await service.estimatedAddress(near: SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 47.6205,
                                                                                                             longitude: -122.3493)))
        try await service.markPointOfInterestSelected(entityKey: "poi-1")
        let materializedPOI = try await service.materializePointOfInterest(from: locationParameters)

        #expect((fetchedPOI as? GenericLocation)?.name == "Space Needle")
        #expect(fetchedSelections.count == 1)
        #expect(fetchedAddress?.addressLine == "400 Broad St")
        #expect(spatialData.markedPointOfInterestKeys == ["poi-1"])
        #expect(spatialData.materializedLocations.map(\.name) == ["Imported Place"])
        #expect((materializedPOI as? GenericLocation)?.name == "Imported Place")
    }

    @Test
    @MainActor
    func spatialGraphReadServiceBridgesContractGraphQueries() async {
        let spatialData = MockSpatialData()
        let service = ContractBackedSpatialGraphReadService(spatialRead: spatialData)
        let pointOfInterest = GenericLocation(lat: 47.6205, lon: -122.3493, name: "Space Needle")
        let road = TestRoad(key: "road-1",
                            localizedName: "Pine Street",
                            superCategory: SuperCategory.roads.rawValue,
                            coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493))
        let intersection = Intersection.synthesized(key: "intersection-1",
                                                    coordinate: CLLocationCoordinate2D(latitude: 47.6206,
                                                                                       longitude: -122.3494),
                                                    roadIDs: ["road-1"])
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
        let tileSnapshot = SpatialDataTileSnapshot(tile: VectorTile(tileX: 0, tileY: 0, zoom: 16),
                                                   pointsOfInterest: [pointOfInterest],
                                                   intersections: [intersection],
                                                   roads: [road])

        spatialData.pointsOfInterestByKey["poi-1"] = pointOfInterest
        spatialData.roadsByKey["road-1"] = road
        spatialData.roadTypesByKey["road-1"] = "road"
        spatialData.roadRoundaboutsByKey["road-1"] = true
        spatialData.roadCoordinatesByKey["road-1"] = [SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493)]
        spatialData.intersectionsByRoadKey["road-1"] = [intersection]
        spatialData.roadsByIntersectionKey["intersection-1"] = [road]
        spatialData.referenceEntitiesNearByCoordinate[coordinateKey(latitude: 47.6205, longitude: -122.3493)] = [marker]
        spatialData.tileSnapshotsValue = [tileSnapshot]
        spatialData.genericLocationsByCoordinate[coordinateKey(latitude: 47.6205, longitude: -122.3493)] = [pointOfInterest]

        let fetchedPOI = await service.pointOfInterest(byKey: "poi-1")
        let fetchedRoad = await service.road(byKey: "road-1")
        let fetchedRoadType = await service.roadType(forKey: "road-1")
        let fetchedRoundabout = await service.roadIsRoundabout(forKey: "road-1")
        let fetchedCoordinates = await service.roadCoordinates(forKey: "road-1")
        let fetchedIntersections = await service.intersections(forRoadKey: "road-1")
        let fetchedRoads = await service.roads(forIntersectionKey: "intersection-1")
        let fetchedMarkers = await service.markersNear(CLLocationCoordinate2D(latitude: 47.6205, longitude: -122.3493),
                                                       range: 25)
        let fetchedSnapshots = await service.tileSnapshots(around: CLLocation(latitude: 47.6205, longitude: -122.3493),
                                                           radius: 50,
                                                           zoomLevel: 16)
        let fetchedGenericLocations = await service.genericLocations(near: CLLocation(latitude: 47.6205, longitude: -122.3493),
                                                                     range: 25)

        #expect((fetchedPOI as? GenericLocation)?.name == "Space Needle")
        #expect(fetchedRoad?.key == "road-1")
        #expect(fetchedRoadType == "road")
        #expect(fetchedRoundabout)
        #expect(fetchedCoordinates?.first?.latitude == 47.6205)
        #expect(fetchedIntersections.map(\.key) == ["intersection-1"])
        #expect(fetchedRoads.map(\.key) == ["road-1"])
        #expect(fetchedMarkers.map(\.id) == ["marker-1"])
        #expect(fetchedSnapshots.first?.intersections.map(\.key) == ["intersection-1"])
        #expect((fetchedGenericLocations.first as? GenericLocation)?.name == "Space Needle")
    }
}

@MainActor
private final class MockSpatialData: SoundscapeIOSData.SpatialDataContract {
    var routesToReturn: [Route] = []
    var routesByKey: [String: Route] = [:]
    var routeMetadataByKey: [String: RouteReadMetadata] = [:]
    var routesContainingByMarkerID: [String: [Route]] = [:]
    var routeParametersForBackupValue: [RouteParameters] = []
    var distanceByMarkerID: [String: Double] = [:]
    var referenceEntitiesByID: [String: ReferenceEntity] = [:]
    var referenceEntitiesByEntityKey: [String: ReferenceEntity] = [:]
    var referenceEntitiesByCoordinate: [String: ReferenceEntity] = [:]
    var referenceEntitiesByGenericLocation: [String: ReferenceEntity] = [:]
    var referenceMetadataByID: [String: ReferenceReadMetadata] = [:]
    var markerParametersByID: [String: MarkerParameters] = [:]
    var markerParametersByCoordinate: [String: MarkerParameters] = [:]
    var markerParametersByEntityKey: [String: MarkerParameters] = [:]
    var markerParametersForBackupValue: [MarkerParameters] = []
    var cachedAddressRecordsValue: [AddressCacheRecord] = []
    var pointsOfInterestByKey: [String: POI] = [:]
    var roadsByKey: [String: Road] = [:]
    var roadTypesByKey: [String: String] = [:]
    var roadRoundaboutsByKey: [String: Bool] = [:]
    var roadCoordinatesByKey: [String: [SSGeoCoordinate]] = [:]
    var intersectionsByRoadKey: [String: [Intersection]] = [:]
    var roadsByIntersectionKey: [String: [Road]] = [:]
    var tileSnapshotsValue: [SpatialDataTileSnapshot] = []
    var genericLocationsByCoordinate: [String: [POI]] = [:]
    var referenceEntitiesNearByCoordinate: [String: [ReferenceEntity]] = [:]
    var recentlySelectedPOIsValue: [POI] = []
    var estimatedAddressByCoordinate: [String: EstimatedAddressReadData] = [:]
    var addedRoutes: [Route] = []
    var importedRoutes: [Route] = []
    var markedRouteIDs: [String] = []
    var deletedRouteIDs: [String] = []
    var didRemoveAllRoutes = false
    var updatedRoutes: [Route] = []
    var addedReferenceLocations: [GenericLocation] = []
    var addedReferenceEntityKeys: [String] = []
    var updatedReferenceIDs: [String] = []
    var markedReferenceIDs: [String] = []
    var temporarilyFlaggedReferenceIDs: [String] = []
    var removedReferenceIDs: [String] = []
    var importedReferenceEntityIDs: [String] = []
    var didRemoveTemporaryReferenceEntities = false
    var didRemoveAllReferenceEntities = false
    var restoredCachedAddresses: [AddressCacheRecord] = []
    var didCleanCorruptReferenceEntities = false
    var didClearNewReferenceEntitiesAndRoutes = false
    var markedPointOfInterestKeys: [String] = []
    var materializedLocations: [LocationParameters] = []

    func routes() async -> [Route] {
        routesToReturn
    }

    func route(byKey key: String) async -> Route? {
        routesByKey[key]
    }

    func routeMetadata(byKey key: String) async -> RouteReadMetadata? {
        routeMetadataByKey[key]
    }

    func routes(containingMarkerID markerID: String) async -> [Route] {
        routesContainingByMarkerID[markerID] ?? []
    }

    func routeParameters(byKey key: String, context: RouteParameters.Context) async -> RouteParameters? {
        nil
    }

    func routeParametersForBackup() async -> [RouteParameters] {
        routeParametersForBackupValue
    }

    func referenceEntity(byID id: String) async -> ReferenceEntity? {
        referenceEntitiesByID[id]
    }

    func referenceCallout(byID id: String) async -> ReferenceCalloutReadData? {
        nil
    }

    func distanceToClosestLocation(forMarkerID id: String, from location: SSGeoLocation) async -> Double? {
        distanceByMarkerID[id]
    }

    func referenceMetadata(byID id: String) async -> ReferenceReadMetadata? {
        referenceMetadataByID[id]
    }

    func referenceMetadata(byEntityKey key: String) async -> ReferenceReadMetadata? {
        nil
    }

    func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? {
        referenceEntitiesByEntityKey[key]
    }

    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? {
        referenceEntitiesByCoordinate[coordinateKey(coordinate)]
    }

    func referenceEntities() async -> [ReferenceEntity] {
        Array(referenceEntitiesByID.values)
    }

    func cachedAddressRecords() async -> [AddressCacheRecord] {
        cachedAddressRecordsValue
    }

    func estimatedAddress(near location: SSGeoLocation) async -> EstimatedAddressReadData? {
        estimatedAddressByCoordinate[coordinateKey(location.coordinate)]
    }

    func referenceEntities(near coordinate: SSGeoCoordinate, rangeMeters: Double) async -> [ReferenceEntity] {
        referenceEntitiesNearByCoordinate[coordinateKey(coordinate)] ?? []
    }

    func markerParameters(byID id: String) async -> MarkerParameters? {
        markerParametersByID[id]
    }

    func markerParameters(byCoordinate coordinate: SSGeoCoordinate) async -> MarkerParameters? {
        markerParametersByCoordinate[coordinateKey(coordinate)]
    }

    func markerParameters(byEntityKey key: String) async -> MarkerParameters? {
        markerParametersByEntityKey[key]
    }

    func markerParametersForBackup() async -> [MarkerParameters] {
        markerParametersForBackupValue
    }

    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? {
        referenceEntitiesByGenericLocation[coordinateKey(location.geoCoordinate)]
    }

    func recentlySelectedPOIs() async -> [POI] {
        recentlySelectedPOIsValue
    }

    func poi(byKey key: String) async -> POI? {
        pointsOfInterestByKey[key]
    }

    func road(byKey key: String) async -> Road? {
        roadsByKey[key]
    }

    func roadType(forKey key: String) async -> String? {
        roadTypesByKey[key]
    }

    func roadIsRoundabout(forKey key: String) async -> Bool {
        roadRoundaboutsByKey[key] ?? false
    }

    func roadCoordinates(forKey key: String) async -> [SSGeoCoordinate]? {
        roadCoordinatesByKey[key]
    }

    func intersections(forRoadKey key: String) async -> [Intersection] {
        intersectionsByRoadKey[key] ?? []
    }

    func roads(forIntersectionKey key: String) async -> [Road] {
        roadsByIntersectionKey[key] ?? []
    }

    func tileSnapshots(around location: SSGeoLocation, radiusMeters: Double, zoomLevel: UInt) async -> [SpatialDataTileSnapshot] {
        tileSnapshotsValue
    }

    func tiles(forDestinations: Bool, forReferences: Bool, at zoomLevel: UInt, destination: ReferenceEntity?) async -> Set<VectorTile> {
        []
    }

    func genericLocations(near location: SSGeoLocation, rangeMeters: Double?) async -> [POI] {
        genericLocationsByCoordinate[coordinateKey(location.coordinate)] ?? []
    }

    func addRoute(_ route: Route) async throws {
        addedRoutes.append(route)
    }

    func markRouteSelected(id: String) async throws {
        markedRouteIDs.append(id)
    }

    func deleteRoute(id: String) async throws {
        deletedRouteIDs.append(id)
    }

    func removeAllRoutes() async throws {
        didRemoveAllRoutes = true
    }

    func updateRoute(_ route: Route) async throws {
        updatedRoutes.append(route)
    }

    func addReferenceEntity(entityKey: String, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        addedReferenceEntityKeys.append(entityKey)
        return "reference-\(addedReferenceEntityKeys.count)"
    }

    func addReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        addedReferenceLocations.append(location)
        return "reference-\(addedReferenceLocations.count)"
    }

    func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String {
        "temp-entity"
    }

    func addTemporaryReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?) async throws -> String {
        "temp-location"
    }

    func updateReferenceEntity(id: String, location: SSGeoCoordinate?, nickname: String?, estimatedAddress: String?, annotation: String?) async throws {
        updatedReferenceIDs.append(id)
    }

    func markReferenceEntitySelected(id: String) async throws {
        markedReferenceIDs.append(id)
    }

    func setReferenceEntityTemporary(id: String, temporary: Bool) async throws {
        if temporary {
            temporarilyFlaggedReferenceIDs.append(id)
        }
    }

    func markPointOfInterestSelected(entityKey: String) async throws {
        markedPointOfInterestKeys.append(entityKey)
    }

    func removeReferenceEntity(id: String) async throws {
        removedReferenceIDs.append(id)
    }

    func importReferenceEntityFromCloud(markerParameters: MarkerParameters, entity: POI) async throws {
        if let id = markerParameters.id {
            importedReferenceEntityIDs.append(id)
        }
    }

    func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
        materializedLocations.append(location)
        return GenericLocation(lat: location.coordinate.latitude,
                               lon: location.coordinate.longitude,
                               name: location.name)
    }

    func removeTemporaryReferenceEntities() async throws {
        didRemoveTemporaryReferenceEntities = true
    }

    func removeAllReferenceEntities() async throws {
        didRemoveAllReferenceEntities = true
    }

    func clearNewReferenceEntitiesAndRoutes() async throws {
        didClearNewReferenceEntitiesAndRoutes = true
    }

    func cleanCorruptReferenceEntities() async throws {
        didCleanCorruptReferenceEntities = true
    }

    func importRouteFromCloud(_ route: Route) async throws {
        importedRoutes.append(route)
    }

    func restoreCachedAddresses(_ addresses: [AddressCacheRecord]) async throws {
        restoredCachedAddresses = addresses
    }

    private func coordinateKey(_ coordinate: SSGeoCoordinate) -> String {
        "\(coordinate.latitude),\(coordinate.longitude)"
    }
}

private func makeRoute(id: String, name: String, markerID: String) -> Route {
    Route(id: id,
          name: name,
          routeDescription: nil,
          waypoints: [RouteWaypoint(index: 0, markerId: markerID, importedReferenceEntity: nil)])
}

private func coordinateKey(latitude: Double, longitude: Double) -> String {
    "\(latitude),\(longitude)"
}

private struct TestRoad: Road {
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
