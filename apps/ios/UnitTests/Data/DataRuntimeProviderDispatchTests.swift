//
//  DataRuntimeProviderDispatchTests.swift
//  UnitTests
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import XCTest
import CoreLocation
import SSDataContracts
import SSGeo
@testable import SoundscapeIOSRealm
import SoundscapeIOSData
@testable import Soundscape

@MainActor
final class DataRuntimeProviderDispatchTests: XCTestCase {
    private enum MockError: Error {
        case expected
    }

    private final class MockDataRuntimeProviders: DataRuntimeProviders {
        var routeLocation: CLLocation?
        var routeID: String?
        var routeMotion: String = "test-motion"
        var routeDeactivateCount = 0
        var routeStored: [Route] = []
        var routeUpdated: [Route] = []
        var routeRemoved: [Route] = []
        var routeAddedIDs: [String] = []
        var routeUpdatedIDs: [String] = []
        var routeDeletedIDs: [String] = []

        var referenceUpdatedMarkerParameters: [MarkerParameters] = []
        var referenceRemovedCloudMarkerIDs: [String] = []
        var referenceAddedIDs: [String] = []
        var referenceAddedTypes: [String?] = []
        var referenceAddedContexts: [String?] = []
        var referenceAddedNotifyFlags: [Bool] = []
        var referenceUpdatedIDs: [String] = []
        var referenceUpdatedContexts: [String?] = []
        var referenceNotifiedUpdatedEntityIDs: [String] = []
        var referenceNotifiedRemovedEntityIDs: [String] = []
        var referenceRemovedEntityIDs: [String] = []
        var referenceSetDestinationResult = false
        var referenceSetDestinationError: Error?
        var referenceClearError: Error?
        var referenceRemovedCalloutMarkerIDs: [String] = []

        var destinationLocation: CLLocation?
        var routeGuidanceActive = false
        var routeOrTourGuidanceActive = false
        var beaconCalloutBlocked = false
        var destinationProcessedEventNames: [String] = []
        var spatialTilePresenceByQuadKey: [String: Bool] = [:]
        var spatialTileNeedsFetchByQuadKey: [String: Bool] = [:]
        var spatialReplacedTiles: [(VectorTile, TileData)] = []
        var spatialExtendedTileExpirations: [VectorTile] = []
        var spatialExpiredAllTilesCount = 0

        var spatialDataContextLocation: CLLocation?
        var didPerformInitialCloudSync = false
        var didClearCalloutHistory = false
        var appIsInNormalState = false
        var updatedAudioEngineLocations: [CLLocation] = []
        var spatialDataContextProcessedEventNames: [String] = []

        func routeIntegration() -> RouteRuntime.Integration {
            .init(
                currentUserLocation: { [self] in routeLocation },
                activeRouteDatabaseID: { [self] in routeID },
                deactivateActiveBehavior: { [self] in routeDeactivateCount += 1 },
                storeRouteInCloud: { [self] route in routeStored.append(route) },
                updateRouteInCloud: { [self] route in routeUpdated.append(route) },
                removeRouteFromCloud: { [self] route in routeRemoved.append(route) },
                currentMotionActivityRawValue: { [self] in routeMotion },
                didAddRoute: { [self] id in routeAddedIDs.append(id) },
                didUpdateRoute: { [self] id in routeUpdatedIDs.append(id) },
                didDeleteRoute: { [self] id in routeDeletedIDs.append(id) }
            )
        }

        func referenceIntegration() -> ReferenceEntityRuntime.Integration {
            .init(
                updateReferenceInCloud: { [self] markerParameters in
                    referenceUpdatedMarkerParameters.append(markerParameters)
                },
                removeReferenceFromCloud: { [self] markerID in
                    referenceRemovedCloudMarkerIDs.append(markerID)
                },
                didAddReferenceEntity: { [self] id, type, _, context, notify in
                    referenceAddedIDs.append(id)
                    referenceAddedTypes.append(type?.rawValue)
                    referenceAddedContexts.append(context)
                    referenceAddedNotifyFlags.append(notify)
                },
                didUpdateReferenceEntity: { [self] id, _, context in
                    referenceUpdatedIDs.append(id)
                    referenceUpdatedContexts.append(context)
                },
                notifyReferenceEntityUpdated: { [self] id in
                    referenceNotifiedUpdatedEntityIDs.append(id)
                },
                notifyReferenceEntityRemoved: { [self] id in
                    referenceNotifiedRemovedEntityIDs.append(id)
                },
                didRemoveReferenceEntity: { [self] id in
                    referenceRemovedEntityIDs.append(id)
                },
                setDestinationTemporaryIfMatchingID: { [self] _ in
                    if let referenceSetDestinationError {
                        throw referenceSetDestinationError
                    }

                    return referenceSetDestinationResult
                },
                clearDestinationForCacheReset: { [self] in
                    if let referenceClearError {
                        throw referenceClearError
                    }
                },
                removeCalloutHistoryForMarkerID: { [self] markerID in
                    referenceRemovedCalloutMarkerIDs.append(markerID)
                }
            )
        }

        func destinationManagerCurrentUserLocation() -> CLLocation? {
            destinationLocation
        }

        func destinationManagerIsRouteGuidanceActive() -> Bool {
            routeGuidanceActive
        }

        func destinationManagerIsRouteOrTourGuidanceActive() -> Bool {
            routeOrTourGuidanceActive
        }

        func destinationManagerIsBeaconCalloutGeneratorBlocked() -> Bool {
            beaconCalloutBlocked
        }

        func destinationManagerProcessEvent(_ event: Event) {
            destinationProcessedEventNames.append(event.name)
        }

        func spatialDataContextCurrentUserLocation() -> CLLocation? {
            spatialDataContextLocation
        }

        func spatialDataContextPerformInitialCloudSync(_ completion: @escaping () -> Void) {
            didPerformInitialCloudSync = true
            completion()
        }

        func spatialDataContextClearCalloutHistory() {
            didClearCalloutHistory = true
        }

        func spatialDataContextIsApplicationInNormalState() -> Bool {
            appIsInNormalState
        }

        func spatialDataContextUpdateAudioEngineUserLocation(_ location: CLLocation) {
            updatedAudioEngineLocations.append(location)
        }

        func spatialDataContextProcessEvent(_ event: Event) {
            spatialDataContextProcessedEventNames.append(event.name)
        }
    }

    override func tearDown() {
        SpatialDataEntityDebugRuntime.resetForTesting()
        RouteRuntime.resetForTesting()
        SpatialDataCacheRuntime.resetForTesting()
        RealmBackendSupportRuntime.resetForTesting()
        ReferenceEntityRuntime.resetForTesting()
        RealmMigrationRuntime.resetForTesting()
        DataRuntimeProviderRegistry.resetForTesting()
        super.tearDown()
    }

    func testRouteRuntimeDispatchesToConfiguredProvider() {
        let provider = MockDataRuntimeProviders()
        let location = CLLocation(latitude: 47.62, longitude: -122.35)
        provider.routeLocation = location
        provider.routeID = "route-123"
        provider.routeMotion = "walking"
        RouteRuntime.configure(with: provider.routeIntegration())

        let route = Route()

        XCTAssertEqual(RouteRuntime.currentUserLocation(), location)
        XCTAssertEqual(RouteRuntime.activeRouteDatabaseID(), "route-123")
        XCTAssertEqual(RouteRuntime.currentMotionActivityRawValue(), "walking")

        RouteRuntime.deactivateActiveBehavior()
        RouteRuntime.storeRouteInCloud(route)
        RouteRuntime.updateRouteInCloud(route)
        RouteRuntime.removeRouteFromCloud(route)
        RouteRuntime.didAddRoute(id: "route-added")
        RouteRuntime.didUpdateRoute(id: "route-updated")
        RouteRuntime.didDeleteRoute(id: "route-deleted")

        XCTAssertEqual(provider.routeDeactivateCount, 1)
        XCTAssertEqual(provider.routeStored.count, 1)
        XCTAssertEqual(provider.routeUpdated.count, 1)
        XCTAssertEqual(provider.routeRemoved.count, 1)
        XCTAssertEqual(provider.routeAddedIDs, ["route-added"])
        XCTAssertEqual(provider.routeUpdatedIDs, ["route-updated"])
        XCTAssertEqual(provider.routeDeletedIDs, ["route-deleted"])
    }

    func testRouteRuntimeRouteMutationHelpersComposeConfiguredProvider() {
        let provider = MockDataRuntimeProviders()
        var route = Route()
        route.id = "route-semantic"
        provider.routeID = route.id
        RouteRuntime.configure(with: provider.routeIntegration())

        RouteRuntime.didPersistAddedRoute(route)
        RouteRuntime.didPersistUpdatedRoute(route)
        RouteRuntime.willDeletePersistedRoute(route)
        RouteRuntime.didDeletePersistedRoute(id: route.id)

        XCTAssertEqual(provider.routeStored.count, 1)
        XCTAssertEqual(provider.routeUpdated.count, 1)
        XCTAssertEqual(provider.routeRemoved.count, 1)
        XCTAssertEqual(provider.routeAddedIDs, [route.id])
        XCTAssertEqual(provider.routeUpdatedIDs, [route.id])
        XCTAssertEqual(provider.routeDeletedIDs, [route.id])
        XCTAssertEqual(provider.routeDeactivateCount, 1)
    }

    func testSpatialDataCacheRuntimeDispatchesToConfiguredIntegration() {
        var didMissGeocodeCoordinateResultsCount = 0
        var configureDefaultsCount = 0
        var roadLookupKeys: [String?] = []
        var intersectionRoadLookupKeys: [String] = []
        var roadCoordinateLookupKeys: [String] = []
        var roadRoundaboutLookupKeys: [String] = []
        var roadTypeLookupKeys: [String] = []
        var poiLookupKeys: [String?] = []
        var intersectionLookupKeys: [String?] = []
        var referenceEntityLookupIDs: [String] = []
        var tileFetchStatusByQuadKey: [String: SpatialDataCacheRuntime.TileFetchStatus] = [:]
        var replacedTiles: [(VectorTile, TileData)] = []
        var extendedTileExpirations: [VectorTile] = []
        var expiredAllTilesCount = 0
        let expectedPOI = GenericLocation(lat: 47.61, lon: -122.33, name: "Runtime POI")
        let expectedIntersection = Intersection()
        let expectedRoadParameters = LocationParameters(name: "Runtime Road",
                                                        address: nil,
                                                        coordinate: CoordinateParameters(latitude: 47.61,
                                                                                         longitude: -122.33),
                                                        entity: nil)
        let expectedRoad = GDASpatialDataResultEntity(id: "runtime-road", parameters: expectedRoadParameters)
        let expectedReferenceEntity = ReferenceEntity(id: "reference-id",
                                                      entityKey: "entity-key",
                                                      lastUpdatedDate: nil,
                                                      lastSelectedDate: nil,
                                                      isNew: false,
                                                      isTemp: true,
                                                      coordinate: SSGeoCoordinate(latitude: 47.61,
                                                                                  longitude: -122.33),
                                                      nickname: "nickname",
                                                      estimatedAddress: "estimated-address",
                                                      annotation: nil)
        let expectedAddress = GeocodedAddress(name: "Runtime Address",
                                              location: CLLocation(latitude: 47.62, longitude: -122.34),
                                              addressLine: "Runtime Address",
                                              streetName: "Runtime Street",
                                              subThoroughfare: nil)

        SpatialDataCacheRuntime.configure(
            with: .init(
                didMissGeocodeCoordinateResults: {
                    didMissGeocodeCoordinateResultsCount += 1
                },
                configureDefaults: {
                    configureDefaultsCount += 1
                },
                roadByKey: { key in
                    roadLookupKeys.append(key)
                    return nil
                },
                roadsForIntersectionKey: { key in
                    intersectionRoadLookupKeys.append(key)
                    return key == "intersection-key" ? [expectedRoad] : []
                },
                roadCoordinatesForKey: { key in
                    roadCoordinateLookupKeys.append(key)
                    guard key == "road-key" else {
                        return nil
                    }

                    return [
                        CLLocationCoordinate2D(latitude: 47.61, longitude: -122.33),
                        CLLocationCoordinate2D(latitude: 47.62, longitude: -122.34),
                    ]
                },
                roadIsRoundaboutForKey: { key in
                    roadRoundaboutLookupKeys.append(key)
                    return key == "roundabout-road-key"
                },
                roadTypeForKey: { key in
                    roadTypeLookupKeys.append(key)
                    switch key {
                    case "road-key":
                        return "road"
                    case "other-road-key":
                        return "service_road"
                    default:
                        return nil
                    }
                },
                poiByKey: { key in
                    poiLookupKeys.append(key)
                    return key == "poi-key" ? expectedPOI : nil
                },
                intersectionsForRoadKey: { key in
                    roadLookupKeys.append(key)
                    return key == "road-key" ? [expectedIntersection] : []
                },
                intersectionByKey: { key in
                    intersectionLookupKeys.append(key)
                    return key == "intersection-key" ? expectedIntersection : nil
                },
                fetchEstimatedAddress: { location, completion in
                    if location.coordinate.latitude == expectedAddress.location.coordinate.latitude,
                       location.coordinate.longitude == expectedAddress.location.coordinate.longitude {
                        completion(expectedAddress.estimatedAddressReadData)
                    } else {
                        completion(nil)
                    }
                },
                referenceEntityByID: { id in
                    referenceEntityLookupIDs.append(id)
                    return id == "reference-id" ? expectedReferenceEntity : nil
                },
                tileFetchStatus: { tile in
                    tileFetchStatusByQuadKey[tile.quadKey] ?? .missing
                },
                replaceTile: { tile, data in
                    replacedTiles.append((tile, data))
                },
                extendTileExpiration: { tile in
                    extendedTileExpirations.append(tile)
                },
                expireAllTiles: {
                    expiredAllTilesCount += 1
                }
            )
        )

        SpatialDataCacheRuntime.configureDefaults()
        SpatialDataCacheRuntime.didMissGeocodeCoordinateResults()
        XCTAssertEqual(configureDefaultsCount, 1)

        XCTAssertEqual(didMissGeocodeCoordinateResultsCount, 1)
        XCTAssertNil(SpatialDataCacheRuntime.poi(by: "road-key") as? Road)
        XCTAssertEqual(roadLookupKeys, ["road-key"])
        XCTAssertEqual(SpatialDataCacheRuntime.roadCoordinates(forKey: "road-key")?.count, 2)
        XCTAssertEqual(roadCoordinateLookupKeys, ["road-key"])
        XCTAssertFalse(SpatialDataCacheRuntime.roadIsRoundabout(forKey: "road-key"))
        XCTAssertEqual(roadRoundaboutLookupKeys, ["road-key"])
        XCTAssertEqual(SpatialDataCacheRuntime.roadType(forKey: "road-key"), "road")
        XCTAssertEqual(roadTypeLookupKeys, ["road-key"])
        XCTAssertEqual(SpatialDataCacheRuntime.poi(by: "poi-key")?.localizedName, expectedPOI.localizedName)
        XCTAssertEqual(poiLookupKeys, ["poi-key"])
        XCTAssertEqual(SpatialDataCacheRuntime.intersection(by: "intersection-key")?.key, expectedIntersection.key)
        XCTAssertEqual(intersectionLookupKeys, ["intersection-key"])
        XCTAssertEqual(SpatialDataCacheRuntime.roads(forIntersectionKey: expectedIntersection.key).map(\.key), [expectedRoad.key])
        XCTAssertEqual(intersectionRoadLookupKeys, ["intersection-key"])
        let destinationStore = SpatialDataDestinationEntityStore()
        XCTAssertEqual(destinationStore.destinationPOI(forReferenceID: "reference-id")?.localizedName, expectedReferenceEntity.nickname)
        XCTAssertEqual(destinationStore.destinationEntityKey(forReferenceID: "reference-id"), expectedReferenceEntity.entityKey)
        XCTAssertEqual(destinationStore.destinationIsTemporary(forReferenceID: "reference-id"), expectedReferenceEntity.isTemp)
        XCTAssertEqual(destinationStore.destinationNickname(forReferenceID: "reference-id"), expectedReferenceEntity.nickname)
        XCTAssertEqual(destinationStore.destinationEstimatedAddress(forReferenceID: "reference-id"), expectedReferenceEntity.estimatedAddress)
        XCTAssertEqual(referenceEntityLookupIDs, ["reference-id", "reference-id", "reference-id", "reference-id", "reference-id"])

        let expectation = expectation(description: "estimated address completion")
        SpatialDataCacheRuntime.fetchEstimatedAddress(for: expectedAddress.location) { address in
            XCTAssertEqual(address?.addressLine, expectedAddress.addressLine)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1.0)

        let expectedTile = VectorTile(tileX: 1, tileY: 2, zoom: 3)
        tileFetchStatusByQuadKey[expectedTile.quadKey] = .current
        let replacementTileData = TileData()

        XCTAssertEqual(try XCTUnwrap(try? SpatialDataCacheRuntime.tileFetchStatus(for: expectedTile)), .current)
        XCTAssertNoThrow(try SpatialDataCacheRuntime.replaceTile(expectedTile, with: replacementTileData))
        XCTAssertNoThrow(try SpatialDataCacheRuntime.refreshCachedTile(expectedTile))
        XCTAssertNoThrow(try SpatialDataCacheRuntime.expireCachedTiles())

        XCTAssertEqual(replacedTiles.count, 1)
        XCTAssertEqual(replacedTiles.first?.0.quadKey, expectedTile.quadKey)
        XCTAssertTrue(replacedTiles.first?.1 === replacementTileData)
        XCTAssertEqual(extendedTileExpirations.map(\.quadKey), [expectedTile.quadKey])
        XCTAssertEqual(expiredAllTilesCount, 1)
    }

    func testPOIAddressCacheRecordProjectionPreservesRealmBackedFields() throws {
        let date = Date(timeIntervalSince1970: 123)
        let address = Address()
        address.key = "address-key"
        address.lastSelectedDate = date
        address.name = "Test Address"
        address.addressLine = "1 Main St"
        address.streetName = "Main St"
        address.setValue(47.6205, forKey: "latitude")
        address.setValue(-122.3493, forKey: "longitude")
        address.centroidLatitude = 47.6206
        address.centroidLongitude = -122.3494
        address.setValue("main search", forKey: "searchString")

        let record = SSDataContracts.AddressCacheRecord(
            key: address.key,
            lastSelectedDate: address.lastSelectedDate,
            name: address.name,
            estimatedAddress: SSDataContracts.EstimatedAddressReadData(
                addressLine: address.addressLine,
                streetName: address.streetName,
                subThoroughfare: nil
            ),
            coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493),
            centroidCoordinate: SSGeoCoordinate(latitude: 47.6206, longitude: -122.3494),
            searchString: "main search"
        )

        XCTAssertEqual(record.key, "address-key")
        XCTAssertEqual(record.lastSelectedDate, date)
        XCTAssertEqual(record.name, "Test Address")
        XCTAssertEqual(record.estimatedAddress?.addressLine, "1 Main St")
        XCTAssertEqual(record.estimatedAddress?.streetName, "Main St")
        XCTAssertEqual(record.coordinate.latitude, 47.6205)
        XCTAssertEqual(record.coordinate.longitude, -122.3493)
        XCTAssertEqual(record.centroidCoordinate.latitude, 47.6206)
        XCTAssertEqual(record.centroidCoordinate.longitude, -122.3494)
        XCTAssertEqual(record.searchString, "main search")
    }

    func testReferenceEntityRuntimeDispatchesAndPropagatesErrors() async {
        let provider = MockDataRuntimeProviders()
        provider.referenceSetDestinationResult = true
        ReferenceEntityRuntime.configure(with: provider.referenceIntegration())

        let entity = ReferenceEntity(id: UUID().uuidString,
                                     entityKey: nil,
                                     lastUpdatedDate: nil,
                                     lastSelectedDate: nil,
                                     isNew: false,
                                     isTemp: false,
                                     coordinate: SSGeoCoordinate(latitude: 47.60, longitude: -122.34),
                                     nickname: nil,
                                     estimatedAddress: nil,
                                     annotation: nil)

        let destinationWasRetained = (try? await ReferenceEntityRuntime.setDestinationTemporaryIfMatchingID("destination-1")) ?? false
        XCTAssertTrue(destinationWasRetained)

        let cloudEntity = GenericLocation(lat: 47.63,
                                          lon: -122.32,
                                          name: "Cloud Marker")
        let cloudLocation = LocationParameters(
            name: cloudEntity.name,
            address: cloudEntity.addressLine,
            coordinate: CoordinateParameters(latitude: cloudEntity.latitude, longitude: cloudEntity.longitude),
            entity: nil
        )
        let markerParameters = MarkerParameters(
            id: entity.id,
            nickname: entity.nickname,
            annotation: entity.annotation,
            estimatedAddress: nil,
            lastUpdatedDate: entity.lastUpdatedDate,
            location: cloudLocation
        )
        ReferenceEntityRuntime.updateReferenceInCloud(markerParameters)
        ReferenceEntityRuntime.removeReferenceFromCloud(markerID: entity.id)
        ReferenceEntityRuntime.didAddReferenceEntity(id: entity.id,
                                                     type: .poi,
                                                     includesAnnotation: true,
                                                     context: "test",
                                                     notify: true)
        ReferenceEntityRuntime.didUpdateReferenceEntity(id: entity.id,
                                                        includesAnnotation: false,
                                                        context: "edit")
        ReferenceEntityRuntime.notifyReferenceEntityUpdated(id: "marker-update-notify")
        ReferenceEntityRuntime.notifyReferenceEntityRemoved(id: "marker-notify")
        ReferenceEntityRuntime.didRemoveReferenceEntity(id: entity.id)
        ReferenceEntityRuntime.removeCalloutHistoryForMarkerID("marker-1")

        XCTAssertEqual(provider.referenceUpdatedMarkerParameters.count, 1)
        XCTAssertEqual(provider.referenceRemovedCloudMarkerIDs, [entity.id])
        XCTAssertEqual(provider.referenceAddedIDs, [entity.id])
        XCTAssertEqual(provider.referenceAddedTypes, ["poi"])
        XCTAssertEqual(provider.referenceAddedContexts, ["test"])
        XCTAssertEqual(provider.referenceAddedNotifyFlags, [true])
        XCTAssertEqual(provider.referenceUpdatedIDs, [entity.id])
        XCTAssertEqual(provider.referenceUpdatedContexts, ["edit"])
        XCTAssertEqual(provider.referenceNotifiedUpdatedEntityIDs, ["marker-update-notify"])
        XCTAssertEqual(provider.referenceNotifiedRemovedEntityIDs, ["marker-notify"])
        XCTAssertEqual(provider.referenceRemovedEntityIDs, [entity.id])
        XCTAssertEqual(provider.referenceRemovedCalloutMarkerIDs, ["marker-1"])

        provider.referenceSetDestinationError = MockError.expected
        do {
            _ = try await ReferenceEntityRuntime.setDestinationTemporaryIfMatchingID("destination-2")
            XCTFail("Expected setDestinationTemporaryIfMatchingID to throw")
        } catch {
            // expected
        }

        provider.referenceClearError = MockError.expected
        do {
            try await ReferenceEntityRuntime.clearDestinationForCacheReset()
            XCTFail("Expected clearDestinationForCacheReset to throw")
        } catch {
            // expected
        }
    }

    func testReferenceEntityRuntimeMutationHelpersComposeConfiguredProvider() async throws {
        let provider = MockDataRuntimeProviders()
        ReferenceEntityRuntime.configure(with: provider.referenceIntegration())

        let entity = ReferenceEntity(id: "marker-runtime-1",
                                     entityKey: nil,
                                     lastUpdatedDate: nil,
                                     lastSelectedDate: nil,
                                     isNew: false,
                                     isTemp: false,
                                     coordinate: SSGeoCoordinate(latitude: 47.60, longitude: -122.34),
                                     nickname: "Marker",
                                     estimatedAddress: "Address",
                                     annotation: "Annotation")
        let cloudEntity = GenericLocation(lat: 47.63,
                                          lon: -122.32,
                                          name: "Cloud Marker")
        let cloudLocation = LocationParameters(
            name: cloudEntity.name,
            address: cloudEntity.addressLine,
            coordinate: CoordinateParameters(latitude: cloudEntity.latitude, longitude: cloudEntity.longitude),
            entity: nil
        )
        let markerParameters = MarkerParameters(
            id: entity.id,
            nickname: entity.nickname,
            annotation: entity.annotation,
            estimatedAddress: entity.estimatedAddress,
            lastUpdatedDate: entity.lastUpdatedDate,
            location: cloudLocation
        )

        ReferenceEntityRuntime.didPersistAddedReferenceEntity(id: entity.id,
                                                              type: .poi,
                                                              includesAnnotation: true,
                                                              context: "add",
                                                              notify: true,
                                                              markerParameters: markerParameters)
        ReferenceEntityRuntime.didPersistUpdatedReferenceEntity(id: entity.id,
                                                                includesAnnotation: true,
                                                                context: "edit",
                                                                markerParameters: markerParameters)
        ReferenceEntityRuntime.didPersistReferenceEntitySelection(id: "selected-marker")
        ReferenceEntityRuntime.didPersistReferenceEntityTemporaryState(id: "temporary-marker")

        let removalResult = try await ReferenceEntityRuntime.prepareToRemoveReferenceEntity(id: "marker-history",
                                                                                            entityKey: .some(nil))
        XCTAssertEqual(removalResult, .readyForDeletion)
        ReferenceEntityRuntime.willDeletePersistedReferenceEntity(id: entity.id)
        ReferenceEntityRuntime.didDeletePersistedReferenceEntity(id: entity.id)
        try await ReferenceEntityRuntime.prepareForCacheReset()

        XCTAssertEqual(provider.referenceUpdatedMarkerParameters.count, 2)
        XCTAssertEqual(provider.referenceAddedIDs, [entity.id])
        XCTAssertEqual(provider.referenceUpdatedIDs, [entity.id])
        XCTAssertEqual(provider.referenceNotifiedUpdatedEntityIDs, ["selected-marker", "temporary-marker"])
        XCTAssertEqual(provider.referenceRemovedCalloutMarkerIDs, ["marker-history"])
        XCTAssertEqual(provider.referenceRemovedCloudMarkerIDs, [entity.id])
        XCTAssertEqual(provider.referenceRemovedEntityIDs, [entity.id])
    }

    func testSpatialDataEntityDebugRuntimeAndDestinationRuntimeDispatch() {
        let provider = MockDataRuntimeProviders()
        let location = CLLocation(latitude: 47.64, longitude: -122.36)
        provider.destinationLocation = location
        provider.routeGuidanceActive = true
        provider.routeOrTourGuidanceActive = true
        provider.beaconCalloutBlocked = true
        SpatialDataEntityDebugRuntime.configure(with: .init(currentUserLocation: { location }))
        DataRuntimeProviderRegistry.configure(with: provider)

        XCTAssertEqual(SpatialDataEntityDebugRuntime.currentUserLocation(), location)
        XCTAssertEqual(DestinationManagerRuntime.currentUserLocation(), location)
        XCTAssertTrue(DestinationManagerRuntime.isRouteGuidanceActive())
        XCTAssertTrue(DestinationManagerRuntime.isRouteOrTourGuidanceActive())
        XCTAssertTrue(DestinationManagerRuntime.isBeaconCalloutGeneratorBlocked())

        DestinationManagerRuntime.processEvent(BehaviorActivatedEvent())
        XCTAssertEqual(provider.destinationProcessedEventNames, [BehaviorActivatedEvent().name])
    }

    func testSpatialDataContextRuntimeDispatchesToProvider() {
        let provider = MockDataRuntimeProviders()
        let location = CLLocation(latitude: 47.65, longitude: -122.37)
        provider.spatialDataContextLocation = location
        provider.appIsInNormalState = true
        DataRuntimeProviderRegistry.configure(with: provider)

        XCTAssertEqual(SpatialDataContextRuntime.currentUserLocation(), location)
        XCTAssertTrue(SpatialDataContextRuntime.isApplicationInNormalState())

        let syncExpectation = expectation(description: "initial cloud sync completion")
        SpatialDataContextRuntime.performInitialCloudSync {
            syncExpectation.fulfill()
        }

        SpatialDataContextRuntime.clearCalloutHistory()
        SpatialDataContextRuntime.updateAudioEngineUserLocation(location)
        SpatialDataContextRuntime.processEvent(BehaviorActivatedEvent())

        wait(for: [syncExpectation], timeout: 1.0)
        XCTAssertTrue(provider.didPerformInitialCloudSync)
        XCTAssertTrue(provider.didClearCalloutHistory)
        XCTAssertEqual(provider.updatedAudioEngineLocations.count, 1)
        XCTAssertEqual(provider.updatedAudioEngineLocations.first, location)
        XCTAssertEqual(provider.spatialDataContextProcessedEventNames, [BehaviorActivatedEvent().name])
    }

    func testRealmMigrationRuntimeDispatchesToConfiguredIntegration() {
        var migratedRealmNames: [String] = []
        RealmMigrationRuntime.configure(
            with: .init(trackMigrationFailure: { realmName in
                migratedRealmNames.append(realmName)
            })
        )

        RealmMigrationRuntime.trackMigrationFailure(forRealmNamed: "Cache.realm")

        XCTAssertEqual(migratedRealmNames, ["Cache.realm"])
    }

    func testRealmBackendInstallWiresDefaultsAndRuntimeIntegrations() async throws {
        let location = CLLocation(latitude: 47.67, longitude: -122.39)
        var routeAddedIDs: [String] = []
        var routeUpdatedIDs: [String] = []
        var routeDeletedIDs: [String] = []
        var storedRoutes: [Route] = []
        var updatedRoutes: [Route] = []
        var removedRoutes: [Route] = []
        var geocodeMisses = 0
        var updatedMarkerParameters: [MarkerParameters] = []
        var removedCloudMarkerIDs: [String] = []
        var addedReferenceIDs: [String] = []
        var updatedReferenceIDs: [String] = []
        var notifiedUpdatedIDs: [String] = []
        var notifiedRemovedIDs: [String] = []
        var removedReferenceIDs: [String] = []
        var removedCalloutHistoryIDs: [String] = []

        RealmBackend.install(
            with: .init(
                debugCurrentUserLocation: { location },
                routeCurrentUserLocation: { location },
                activeRouteDatabaseID: { "active-route" },
                deactivateActiveBehavior: {},
                storeRouteInCloud: { route in storedRoutes.append(route) },
                updateRouteInCloud: { route in updatedRoutes.append(route) },
                removeRouteFromCloud: { route in removedRoutes.append(route) },
                currentMotionActivityRawValue: { "walking" },
                didAddRoute: { id in routeAddedIDs.append(id) },
                didUpdateRoute: { id in routeUpdatedIDs.append(id) },
                didDeleteRoute: { id in routeDeletedIDs.append(id) },
                didMissGeocodeCoordinateResults: {
                    geocodeMisses += 1
                },
                support: .init(
                    currentLocale: { Locale(identifier: "en_US") },
                    localizedString: { key, arguments in
                        arguments.isEmpty ? key : "\(key):\(arguments.count)"
                    },
                    localizedStringExists: { _ in true },
                    lowercasedWithCurrentLocale: { $0.lowercased(with: Locale(identifier: "en_US")) },
                    isNetworkConnectionAvailable: { true },
                    trackAppleGeocoderRateLimitExceeded: {},
                    logAppInfo: { _ in },
                    logAppError: { _ in },
                    logSpatialDataError: { _ in },
                    logIntersectionInfo: { _ in },
                    logIntersectionWarning: { _ in },
                    logIntersectionError: { _ in }
                ),
                updateReferenceInCloud: { markerParameters in
                    updatedMarkerParameters.append(markerParameters)
                },
                removeReferenceFromCloud: { markerID in
                    removedCloudMarkerIDs.append(markerID)
                },
                didAddReferenceEntity: { id, _, _, _, _ in
                    addedReferenceIDs.append(id)
                },
                didUpdateReferenceEntity: { id, _, _ in
                    updatedReferenceIDs.append(id)
                },
                notifyReferenceEntityUpdated: { id in
                    notifiedUpdatedIDs.append(id)
                },
                notifyReferenceEntityRemoved: { id in
                    notifiedRemovedIDs.append(id)
                },
                didRemoveReferenceEntity: { id in
                    removedReferenceIDs.append(id)
                },
                setDestinationTemporaryIfMatchingID: { _ in false },
                clearDestinationForCacheReset: {},
                removeCalloutHistoryForMarkerID: { markerID in
                    removedCalloutHistoryIDs.append(markerID)
                }
            )
        )

        XCTAssertTrue(DataContractRegistry.spatialData is CompositeSpatialDataContract)
        XCTAssertEqual(SpatialDataEntityDebugRuntime.currentUserLocation(), location)
        XCTAssertEqual(RouteRuntime.currentUserLocation(), location)
        XCTAssertEqual(RouteRuntime.activeRouteDatabaseID(), "active-route")
        XCTAssertEqual(RouteRuntime.currentMotionActivityRawValue(), "walking")

        var route = Route()
        route.id = "route-id"
        RouteRuntime.didPersistAddedRoute(route)
        RouteRuntime.didPersistUpdatedRoute(route)
        RouteRuntime.willDeletePersistedRoute(route)
        RouteRuntime.didDeletePersistedRoute(id: route.id)
        SpatialDataCacheRuntime.didMissGeocodeCoordinateResults()

        let markerParameters = await MarkerParameters(markerId: "marker-id")
        ReferenceEntityRuntime.didPersistAddedReferenceEntity(id: "marker-id",
                                                             type: .poi,
                                                             includesAnnotation: false,
                                                             context: "test",
                                                             notify: true,
                                                             markerParameters: markerParameters)
        ReferenceEntityRuntime.didPersistUpdatedReferenceEntity(id: "marker-id",
                                                                includesAnnotation: false,
                                                                context: "test",
                                                                markerParameters: markerParameters)
        let removalResult = try await ReferenceEntityRuntime.prepareToRemoveReferenceEntity(id: "marker-id",
                                                                                            entityKey: .some(nil))
        ReferenceEntityRuntime.willDeletePersistedReferenceEntity(id: "marker-id")
        ReferenceEntityRuntime.didDeletePersistedReferenceEntity(id: "marker-id")

        XCTAssertEqual(storedRoutes.map(\.id), ["route-id"])
        XCTAssertEqual(updatedRoutes.map(\.id), ["route-id"])
        XCTAssertEqual(removedRoutes.map(\.id), ["route-id"])
        XCTAssertEqual(routeAddedIDs, ["route-id"])
        XCTAssertEqual(routeUpdatedIDs, ["route-id"])
        XCTAssertEqual(routeDeletedIDs, ["route-id"])
        XCTAssertEqual(geocodeMisses, 1)
        XCTAssertEqual(updatedMarkerParameters.map(\.id), ["marker-id", "marker-id"])
        XCTAssertEqual(addedReferenceIDs, ["marker-id"])
        XCTAssertEqual(updatedReferenceIDs, ["marker-id"])
        XCTAssertEqual(notifiedUpdatedIDs, [])
        XCTAssertEqual(notifiedRemovedIDs, [])
        XCTAssertEqual(removedReferenceIDs, ["marker-id"])
        XCTAssertEqual(removedCloudMarkerIDs, ["marker-id"])
        XCTAssertEqual(removedCalloutHistoryIDs, ["marker-id"])
        XCTAssertEqual(removalResult, .readyForDeletion)
    }

    func testRuntimeResetClearsInjectedProviders() {
        let provider = MockDataRuntimeProviders()
        provider.routeLocation = CLLocation(latitude: 47.66, longitude: -122.38)
        SpatialDataEntityDebugRuntime.configure(with: .init(currentUserLocation: { provider.routeLocation }))
        RouteRuntime.configure(with: provider.routeIntegration())
        DataRuntimeProviderRegistry.configure(with: provider)

        XCTAssertNotNil(SpatialDataEntityDebugRuntime.currentUserLocation())
        XCTAssertNotNil(RouteRuntime.currentUserLocation())

        SpatialDataEntityDebugRuntime.resetForTesting()
        RouteRuntime.resetForTesting()
        DataRuntimeProviderRegistry.resetForTesting()

        XCTAssertNil(SpatialDataEntityDebugRuntime.currentUserLocation())
        XCTAssertNil(RouteRuntime.currentUserLocation())
        XCTAssertFalse(DestinationManagerRuntime.isRouteGuidanceActive())
        XCTAssertFalse(SpatialDataContextRuntime.isApplicationInNormalState())
    }
}
