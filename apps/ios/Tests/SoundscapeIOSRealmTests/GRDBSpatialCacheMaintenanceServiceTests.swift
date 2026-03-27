// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataContracts
import SSGeo
import Testing

import SoundscapeIOSData
@testable import SoundscapeIOSRealm

struct GRDBSpatialCacheMaintenanceServiceTests {
    @Test
    @MainActor
    func storesTileMetadataInGRDB() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 0, tileY: 0, zoom: 16)

        try service.storeFetchedTile(
            tile,
            parsedData: ["features": []],
            etag: "etag-1",
            superCategories: [:]
        )

        #expect(try service.tileFetchStatus(for: tile) == .current)
        #expect(try service.cachedTileETag(for: tile) == "etag-1")
    }

    @Test
    @MainActor
    func readsMirroredTileSnapshotsWithoutRealmTileData() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 2, tileY: 3, zoom: 16)

        try service.storeFetchedTile(
            tile,
            parsedData: sampleTilePayload(),
            etag: "etag-snapshot",
            superCategories: [.places: ["amenity", "cafe"]]
        )

        let snapshotsByQuadKey = try service.mirroredTileSnapshotsByQuadKey(for: [tile])
        let snapshot = try #require(snapshotsByQuadKey[tile.quadKey])

        #expect(snapshot.tile.quadKey == tile.quadKey)
        #expect(snapshot.roads.map(\.key) == ["ft1"])
        #expect(snapshot.pointsOfInterest.map(\.key) == ["ft2"])
        #expect(snapshot.intersections.map(\.roadKeys) == [["ft1"]])
    }

    @Test
    @MainActor
    func readsLegacyMirroredTileBodiesWithoutReparsingFeatureCollections() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 20, tileY: 21, zoom: 16)
        let tileData = TileData.make(
            withParsedData: sampleTilePayload(),
            quadkey: tile.quadKey,
            etag: "etag-legacy-body",
            superCategories: [.places: ["amenity", "cafe"]]
        )

        try service.storeLegacyTileData(tileData)

        let mirroredTileData = try #require(try service.mirroredTileDataByQuadKey(for: [tile])[tile.quadKey])
        let mirroredRoad = try #require(try service.mirroredRoad(byKey: "ft1"))
        let mirroredIntersections = try service.mirroredIntersections(forRoadKey: "ft1")
        let mirroredTileFetchStatus = try #require(try service.mirroredTileFetchStatus(for: tile))
        let mirroredTileETag = try #require(try service.mirroredCachedTileETag(for: tile))

        #expect(mirroredTileData.tile.quadKey == tile.quadKey)
        #expect(mirroredTileData.roadEntities.map(\.key) == ["ft1"])
        #expect(mirroredTileData.pointOfInterestEntities.map(\.key) == ["ft2"])
        #expect(mirroredTileData.intersectionEntities.map(\.roadKeys) == [["ft1"]])
        #expect(mirroredRoad.key == "ft1")
        #expect(mirroredIntersections.map(\.roadKeys) == [["ft1"]])
        #expect(mirroredTileFetchStatus == .current)
        #expect(mirroredTileETag == "etag-legacy-body")
    }

    @Test
    @MainActor
    func readsMirroredPointAndRelationLookupsWithoutRealmCacheObjects() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 4, tileY: 5, zoom: 16)

        try service.storeFetchedTile(
            tile,
            parsedData: sampleTilePayload(),
            etag: "etag-lookups",
            superCategories: [.places: ["amenity", "cafe"]]
        )

        let pointOfInterest = try #require(try service.mirroredPointOfInterest(byKey: "ft2"))
        let road = try #require(try service.mirroredRoad(byKey: "ft1"))
        let intersections = try service.mirroredIntersections(forRoadKey: "ft1")
        let intersection = try #require(intersections.first)
        let mirroredIntersection = try #require(try service.mirroredIntersection(byKey: intersection.key))
        let roads = try service.mirroredRoads(forIntersectionKey: intersection.key)

        #expect(pointOfInterest.key == "ft2")
        #expect(road.key == "ft1")
        #expect(intersection.roadKeys == ["ft1"])
        #expect(mirroredIntersection.key == intersection.key)
        #expect(roads.map(\.key) == ["ft1"])
    }

    @Test
    @MainActor
    func readsSpatialDataCacheResolvedLookupsFromMirrorWithoutRealmCacheObjects() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 6, tileY: 7, zoom: 16)

        try service.storeFetchedTile(
            tile,
            parsedData: sampleTilePayload(),
            etag: "etag-cache-lookups",
            superCategories: [.places: ["amenity", "cafe"]]
        )

        let pointOfInterest = try #require(SpatialDataCache.resolvedPointOfInterest(byKey: "ft2", using: service))
        let road = try #require(SpatialDataCache.resolvedRoad(byKey: "ft1", using: service))
        let intersections = SpatialDataCache.resolvedIntersections(forRoadKey: "ft1", using: service)
        let intersection = try #require(intersections.first)
        let mirroredIntersection = try #require(SpatialDataCache.resolvedIntersection(byKey: intersection.key, using: service))
        let roads = SpatialDataCache.resolvedRoads(forIntersectionKey: intersection.key, using: service)
        let coordinates = try #require(SpatialDataCache.resolvedRoadCoordinates(forKey: "ft1", using: service))

        #expect(pointOfInterest.key == "ft2")
        #expect(road.key == "ft1")
        #expect(SpatialDataCache.resolvedRoadType(forKey: "ft1", using: service) == "road")
        #expect(SpatialDataCache.resolvedRoadIsRoundabout(forKey: "ft1", using: service) == false)
        #expect(intersection.roadKeys == ["ft1"])
        #expect(mirroredIntersection.key == intersection.key)
        #expect(roads.map(\.key) == ["ft1"])
        #expect(coordinates.count == 2)
    }

    @Test
    @MainActor
    func readsSpatialDataCacheResolvedTileSnapshotsFromMirrorWithoutRealmTileData() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 8, tileY: 9, zoom: 16)

        try service.storeFetchedTile(
            tile,
            parsedData: sampleTilePayload(),
            etag: "etag-resolved-snapshots",
            superCategories: [.places: ["amenity", "cafe"]]
        )

        let snapshots = SpatialDataCache.resolvedTileSnapshots(for: [tile], using: service)
        let snapshot = try #require(snapshots.first)

        #expect(snapshot.tile.quadKey == tile.quadKey)
        #expect(snapshot.pointsOfInterest.map(\.key) == ["ft2"])
        #expect(snapshot.roads.map(\.key) == ["ft1"])
        #expect(snapshot.intersections.map(\.roadKeys) == [["ft1"]])
    }

    @Test
    @MainActor
    func readsSpatialDataCacheResolvedTileDataFromMirrorWithoutRealmTileData() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 12, tileY: 13, zoom: 16)

        try service.storeFetchedTile(
            tile,
            parsedData: sampleTilePayload(),
            etag: "etag-resolved-tiledata",
            superCategories: [.places: ["amenity", "cafe"]]
        )

        let tileData = SpatialDataCache.resolvedTileData(for: [tile], using: service)
        let resolvedTileData = try #require(tileData.first)

        #expect(resolvedTileData.tile.quadKey == tile.quadKey)
        #expect(resolvedTileData.pointOfInterestEntities.map(\.key) == ["ft2"])
        #expect(resolvedTileData.roadEntities.map(\.key) == ["ft1"])
        #expect(resolvedTileData.intersectionEntities.map(\.roadKeys) == [["ft1"]])
    }

    @Test
    @MainActor
    func readsSpatialDataCacheResolvedCachedEntityPredicateLookupsFromMirrorWithoutRealmCacheObjects() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 10, tileY: 11, zoom: 16)

        try service.storeFetchedTile(
            tile,
            parsedData: sampleTilePayload(),
            etag: "etag-predicate-lookups",
            superCategories: [.places: ["amenity", "cafe"]]
        )

        let pointOfInterestEntities = SpatialDataCache.resolvedCachedPointOfInterestEntities(
            matching: NSPredicate(format: "key == %@", "ft2"),
            using: service
        )
        let roadEntities = SpatialDataCache.resolvedCachedPointOfInterestEntities(
            matching: NSPredicate(format: "key == %@", "ft1"),
            using: service
        )

        #expect(pointOfInterestEntities.map(\.key) == ["ft2"])
        #expect(roadEntities.map(\.key) == ["ft1"])
    }

    @Test
    @MainActor
    func backfillsFallbackPointLookupTilesIntoMirrorForRepeatedPOISearches() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 30, tileY: 31, zoom: 16)
        let tileData = TileData.make(
            withParsedData: sampleTilePayload(),
            quadkey: tile.quadKey,
            etag: "etag-fallback-point-lookup",
            superCategories: [.places: ["amenity", "cafe"]]
        )
        var fallbackTileDataLookupCalls = 0

        let pointOfInterest = try #require(
            SpatialDataCache.resolvedFallbackPointOfInterest(
                byKey: "ft2",
                using: service,
                fallbackTileDataLookup: {
                    fallbackTileDataLookupCalls += 1
                    return [tileData]
                }
            )
        )
        let repeatedPointOfInterest = try #require(
            SpatialDataCache.resolvedFallbackPointOfInterest(
                byKey: "ft2",
                using: service,
                fallbackTileDataLookup: {
                    fallbackTileDataLookupCalls += 1
                    return [tileData]
                }
            )
        )
        let mirroredPointOfInterest = try #require(try service.mirroredPointOfInterest(byKey: "ft2"))

        #expect(pointOfInterest.key == "ft2")
        #expect(repeatedPointOfInterest.key == "ft2")
        #expect(mirroredPointOfInterest.key == "ft2")
        #expect(fallbackTileDataLookupCalls == 1)
    }

    @Test
    @MainActor
    func backfillsFallbackPredicateLookupTilesIntoMirrorForRepeatedPOISearches() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 32, tileY: 33, zoom: 16)
        let tileData = TileData.make(
            withParsedData: sampleTilePayload(),
            quadkey: tile.quadKey,
            etag: "etag-fallback-predicate-lookup",
            superCategories: [.places: ["amenity", "cafe"]]
        )
        let predicate = NSPredicate(format: "key == %@", "ft2")
        var fallbackTileDataLookupCalls = 0

        let pointOfInterestEntities = SpatialDataCache.resolvedCachedPointOfInterestEntities(
            matching: predicate,
            using: service,
            fallbackTileDataLookup: {
                fallbackTileDataLookupCalls += 1
                return [tileData]
            }
        )
        let repeatedPointOfInterestEntities = SpatialDataCache.resolvedCachedPointOfInterestEntities(
            matching: predicate,
            using: service,
            fallbackTileDataLookup: {
                fallbackTileDataLookupCalls += 1
                return [tileData]
            }
        )
        let mirroredEntities = try service.mirroredEntities(matching: predicate)

        #expect(pointOfInterestEntities.map(\.key) == ["ft2"])
        #expect(repeatedPointOfInterestEntities.map(\.key) == ["ft2"])
        #expect(mirroredEntities.map(\.key) == ["ft2"])
        #expect(fallbackTileDataLookupCalls == 1)
    }

    @Test
    @MainActor
    func backfillsFallbackTileMetadataIntoMirrorOnceForRepeatedTileMetadataLookups() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 34, tileY: 35, zoom: 16)
        let tileData = TileData.make(
            withParsedData: sampleTilePayload(),
            quadkey: tile.quadKey,
            etag: "etag-fallback-metadata",
            superCategories: [.places: ["amenity", "cafe"]]
        )
        var fallbackTileDataLookupCalls = 0

        let status = try SpatialDataCache.resolvedTileFetchStatus(
            for: tile,
            using: service,
            fallbackTileDataLookup: {
                fallbackTileDataLookupCalls += 1
                return [tileData]
            }
        )
        let etag = try SpatialDataCache.resolvedCachedTileETag(
            for: tile,
            using: service,
            fallbackTileDataLookup: {
                fallbackTileDataLookupCalls += 1
                return [tileData]
            }
        )

        #expect(status == .current)
        #expect(etag == "etag-fallback-metadata")
        #expect(fallbackTileDataLookupCalls == 1)
    }

    @Test
    @MainActor
    func backfillsFallbackTileBodiesIntoMirrorOnceForRepeatedTileDataLookups() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 36, tileY: 37, zoom: 16)
        let tileData = TileData.make(
            withParsedData: sampleTilePayload(),
            quadkey: tile.quadKey,
            etag: "etag-fallback-tiledata",
            superCategories: [.places: ["amenity", "cafe"]]
        )
        var fallbackTileDataLookupCalls = 0

        let resolvedTileData = SpatialDataCache.resolvedTileData(
            for: [tile],
            using: service,
            fallbackTileDataLookup: {
                fallbackTileDataLookupCalls += 1
                return [tileData]
            }
        )
        let repeatedTileData = SpatialDataCache.resolvedTileData(
            for: [tile],
            using: service,
            fallbackTileDataLookup: {
                fallbackTileDataLookupCalls += 1
                return [tileData]
            }
        )

        #expect(resolvedTileData.map(\.tile.quadKey) == [tile.quadKey])
        #expect(repeatedTileData.map(\.tile.quadKey) == [tile.quadKey])
        #expect(fallbackTileDataLookupCalls == 1)
    }

    @Test
    @MainActor
    func backfillsFallbackAddressesIntoMirrorOnceForRepeatedAddressReads() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let record = sampleCachedAddressRecord()
        let address = Address()
        address.key = record.key
        address.lastSelectedDate = record.lastSelectedDate
        address.name = record.name
        address.addressLine = record.estimatedAddress?.addressLine
        address.streetName = record.estimatedAddress?.streetName
        address.latitude = record.coordinate.latitude
        address.longitude = record.coordinate.longitude
        address.centroidLatitude = record.centroidCoordinate.latitude
        address.centroidLongitude = record.centroidCoordinate.longitude
        address.searchString = record.searchString
        var fallbackAddressesLookupCalls = 0

        let resolvedAddress = try #require(
            SpatialDataCache.resolvedAddress(
                byKey: record.key,
                using: service,
                fallbackAddressesLookup: {
                    fallbackAddressesLookupCalls += 1
                    return [address]
                }
            )
        )
        let repeatedResolvedAddress = try #require(
            SpatialDataCache.resolvedAddress(
                byKey: record.key,
                using: service,
                fallbackAddressesLookup: {
                    fallbackAddressesLookupCalls += 1
                    return [address]
                }
            )
        )
        let resolvedAddresses = SpatialDataCache.resolvedCachedAddresses(
            matching: NSPredicate(format: "key == %@", record.key),
            using: service,
            fallbackAddressesLookup: {
                fallbackAddressesLookupCalls += 1
                return [address]
            }
        )
        let resolvedRecords = SpatialDataCache.resolvedCachedAddressRecords(
            using: service,
            fallbackAddressesLookup: {
                fallbackAddressesLookupCalls += 1
                return [address]
            }
        )

        #expect(resolvedAddress.key == record.key)
        #expect(repeatedResolvedAddress.key == record.key)
        #expect(resolvedAddresses.map { $0.key } == [record.key])
        #expect(resolvedRecords.map { $0.key } == [record.key])
        #expect(fallbackAddressesLookupCalls == 1)
    }

    @Test
    @MainActor
    func readsSpatialDataCacheResolvedIntersectionEntitiesFromMirrorWithoutRealmIntersectionObjects() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 14, tileY: 15, zoom: 16)

        try service.storeFetchedTile(
            tile,
            parsedData: sampleTilePayload(),
            etag: "etag-intersection-entities",
            superCategories: [.places: ["amenity", "cafe"]]
        )

        let intersections = SpatialDataCache.resolvedIntersectionEntities(forRoadKey: "ft1", using: service)
        let intersection = try #require(intersections.first)
        let resolvedIntersection = try #require(
            SpatialDataCache.resolvedIntersectionEntity(byKey: intersection.key, using: service)
        )

        #expect(intersection.roadKeys == ["ft1"])
        #expect(resolvedIntersection.key == intersection.key)
    }

    @Test
    @MainActor
    func readsSpatialDataCacheResolvedTileMetadataFromMirrorWithoutRealmTileRows() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 16, tileY: 17, zoom: 16)

        try service.storeFetchedTile(
            tile,
            parsedData: sampleTilePayload(),
            etag: "etag-metadata",
            superCategories: [.places: ["amenity", "cafe"]]
        )

        #expect(try SpatialDataCache.resolvedTileFetchStatus(for: tile, using: service) == .current)
        #expect(try SpatialDataCache.resolvedCachedTileETag(for: tile, using: service) == "etag-metadata")
    }

    @Test
    @MainActor
    func expiresAndRefreshesMirroredTileMetadata() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 1, tileY: 2, zoom: 16)

        try service.storeFetchedTile(
            tile,
            parsedData: ["features": []],
            etag: "etag-2",
            superCategories: [:]
        )
        try service.expireCachedTiles()
        #expect(try service.tileFetchStatus(for: tile) == .stale)

        try service.refreshCachedTile(tile)
        #expect(try service.tileFetchStatus(for: tile) == .current)
    }

    @Test
    @MainActor
    func storesAndReadsMirroredCachedAddresses() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let record = sampleCachedAddressRecord()

        try service.storeCachedAddresses([record])

        let mirroredRecord = try #require(try service.mirroredCachedAddressRecords().first)
        let mirroredAddress = try #require(try service.mirroredAddress(byKey: record.key))

        #expect(mirroredRecord.key == record.key)
        #expect(mirroredRecord.estimatedAddress?.addressLine == record.estimatedAddress?.addressLine)
        #expect(mirroredRecord.estimatedAddress?.subThoroughfare == record.estimatedAddress?.subThoroughfare)
        #expect(mirroredAddress.key == record.key)
        #expect(mirroredAddress.name == record.name)
        #expect(mirroredAddress.searchString == record.searchString)
    }

    @Test
    @MainActor
    func readsSpatialDataCacheResolvedAddressesFromMirrorWithoutRealmAddressObjects() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let record = sampleCachedAddressRecord()

        try service.storeCachedAddresses([record])

        let address = try #require(SpatialDataCache.resolvedAddress(byKey: record.key, using: service))
        let predicateMatches = SpatialDataCache.resolvedCachedAddresses(
            matching: NSPredicate(format: "searchString CONTAINS[cd] %@", "Broad"),
            using: service
        )

        #expect(address.key == record.key)
        #expect(address.name == record.name)
        #expect(predicateMatches.map(\.key) == [record.key])
    }

    @Test
    @MainActor
    func readsSpatialDataCacheResolvedCachedAddressRecordsFromMirrorWithoutRealmAddressObjects() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let record = sampleCachedAddressRecord()

        try service.storeCachedAddresses([record])

        let records = SpatialDataCache.resolvedCachedAddressRecords(using: service)

        #expect(records.map(\.key) == [record.key])
        #expect(records.first?.estimatedAddress?.addressLine == record.estimatedAddress?.addressLine)
    }

    @Test
    @MainActor
    func storesMirroredPointOfInterestSelectionMetadataForMirrorFirstRecents() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 18, tileY: 19, zoom: 16)
        let selectedDate = Date(timeIntervalSince1970: 1_710_000_100)

        try service.storeFetchedTile(
            tile,
            parsedData: sampleTilePayload(),
            etag: "etag-poi-selection",
            superCategories: [.places: ["amenity", "cafe"]]
        )

        let selectedPOI = try #require(
            SpatialDataCache.persistPointOfInterestSelectionDate(forKey: "ft2", to: selectedDate, using: service)
                as? GDASpatialDataResultEntity
        )
        let mirroredPOI = try #require(try service.mirroredPointOfInterest(byKey: "ft2") as? GDASpatialDataResultEntity)
        let recentEntities = SpatialDataCache.resolvedCachedPointOfInterestEntities(
            matching: NSPredicate(format: "lastSelectedDate != NULL"),
            using: service
        )

        #expect(selectedPOI.lastSelectedDate == selectedDate)
        #expect(mirroredPOI.lastSelectedDate == selectedDate)
        #expect(recentEntities.map(\.key) == ["ft2"])
        #expect(recentEntities.first?.lastSelectedDate == selectedDate)
    }

    @Test
    @MainActor
    func backfillsFallbackSelectionWritesIntoMirrorOnceForRepeatedSelectionUpdates() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 38, tileY: 39, zoom: 16)
        let tileData = TileData.make(
            withParsedData: sampleTilePayload(),
            quadkey: tile.quadKey,
            etag: "etag-fallback-selection-write",
            superCategories: [.places: ["amenity", "cafe"]]
        )
        let firstSelectedDate = Date(timeIntervalSince1970: 1_710_000_200)
        let secondSelectedDate = Date(timeIntervalSince1970: 1_710_000_300)
        var fallbackTileDataLookupCalls = 0

        let firstSelectedPOI = try #require(
            SpatialDataCache.persistPointOfInterestSelectionDate(
                forKey: "ft2",
                to: firstSelectedDate,
                using: service,
                fallbackTileDataLookup: {
                    fallbackTileDataLookupCalls += 1
                    return [tileData]
                }
            ) as? GDASpatialDataResultEntity
        )
        let repeatedSelectedPOI = try #require(
            SpatialDataCache.persistPointOfInterestSelectionDate(
                forKey: "ft2",
                to: secondSelectedDate,
                using: service,
                fallbackTileDataLookup: {
                    fallbackTileDataLookupCalls += 1
                    return [tileData]
                }
            ) as? GDASpatialDataResultEntity
        )
        let mirroredPOI = try #require(try service.mirroredPointOfInterest(byKey: "ft2") as? GDASpatialDataResultEntity)
        let recentEntities = SpatialDataCache.resolvedCachedPointOfInterestEntities(
            matching: NSPredicate(format: "lastSelectedDate != NULL"),
            using: service
        )

        #expect(firstSelectedPOI.lastSelectedDate == firstSelectedDate)
        #expect(repeatedSelectedPOI.lastSelectedDate == secondSelectedDate)
        #expect(mirroredPOI.lastSelectedDate == secondSelectedDate)
        #expect(recentEntities.map(\.key) == ["ft2"])
        #expect(recentEntities.first?.lastSelectedDate == secondSelectedDate)
        #expect(fallbackTileDataLookupCalls == 1)
    }

    @Test
    @MainActor
    func fallsBackWhenGRDBMirrorHasNoTile() throws {
        let fallback = MockSpatialCacheFallback()
        fallback.tileStatus = .stale
        fallback.etag = "realm-etag"
        fallback.tracked = [VectorTile(tileX: 5, tileY: 6, zoom: 16)]
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: fallback)
        let tile = VectorTile(tileX: 3, tileY: 4, zoom: 16)

        let status = try service.tileFetchStatus(for: tile)
        let etag = try service.cachedTileETag(for: tile)
        let tracked = service.trackedTiles(at: 16, destinationCoordinate: nil)

        try service.storeFetchedTile(
            tile,
            parsedData: ["features": []],
            etag: "etag-3",
            superCategories: [:]
        )
        try service.refreshCachedTile(tile)
        try service.expireCachedTiles()

        #expect(status == .stale)
        #expect(etag == "realm-etag")
        #expect(tracked == fallback.tracked)
        #expect(fallback.didStoreTile)
        #expect(fallback.didRefreshTile)
        #expect(fallback.didExpireTiles)
        #expect(fallback.didAskForStatus)
        #expect(fallback.didAskForETag)
        #expect(fallback.didAskForTrackedTiles)
    }
}

@MainActor
private final class MockSpatialCacheFallback: SpatialCacheMaintenanceService {
    var tileStatus: SpatialCacheTileFetchStatus = .missing
    var etag = ""
    var tracked: Set<VectorTile> = []
    var didStoreTile = false
    var didRefreshTile = false
    var didExpireTiles = false
    var didAskForStatus = false
    var didAskForETag = false
    var didAskForTrackedTiles = false

    func clearCacheFiles() -> Bool {
        true
    }

    func tileFetchStatus(for tile: VectorTile) throws -> SpatialCacheTileFetchStatus {
        didAskForStatus = true
        return tileStatus
    }

    func storeFetchedTile(
        _ tile: VectorTile,
        parsedData json: [String: Any],
        etag: String,
        superCategories: SuperCategories
    ) throws {
        didStoreTile = true
    }

    func trackedTiles(at zoomLevel: UInt, destinationCoordinate: CLLocationCoordinate2D?) -> Set<VectorTile> {
        didAskForTrackedTiles = true
        return tracked
    }

    func refreshCachedTile(_ tile: VectorTile) throws {
        didRefreshTile = true
    }

    func expireCachedTiles() throws {
        didExpireTiles = true
    }

    nonisolated func cachedTileETag(for tile: VectorTile) throws -> String {
        MainActor.assumeIsolated {
            didAskForETag = true
            return etag
        }
    }
}

private func makeDatabaseURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("sqlite")
}

private func sampleTilePayload() -> [String: Any] {
    [
        "features": [
            [
                "osm_ids": [1],
                "feature_type": "highway",
                "feature_value": "residential",
                "geometry": [
                    "type": "LineString",
                    "coordinates": [
                        [-122.3493, 47.6205],
                        [-122.3489, 47.6208],
                    ],
                ],
                "priority": 1,
                "properties": [
                    "name": "Pine Street",
                ],
            ],
            [
                "osm_ids": [1],
                "feature_type": "calculated",
                "feature_value": "gd_intersection",
                "geometry": [
                    "type": "Point",
                    "coordinates": [-122.3490, 47.6207],
                ],
                "priority": 1,
                "properties": [:],
            ],
            [
                "osm_ids": [2],
                "feature_type": "amenity",
                "feature_value": "cafe",
                "geometry": [
                    "type": "Point",
                    "coordinates": [-122.3491, 47.6206],
                ],
                "priority": 1,
                "properties": [
                    "name": "Tile Cafe",
                ],
            ],
        ],
    ]
}

private func sampleCachedAddressRecord() -> AddressCacheRecord {
    AddressCacheRecord(
        key: "address-1",
        lastSelectedDate: Date(timeIntervalSince1970: 1_710_000_000),
        name: "Space Needle",
        estimatedAddress: EstimatedAddressReadData(
            addressLine: "400 Broad St",
            streetName: "Broad St",
            subThoroughfare: "400"
        ),
        coordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493),
        centroidCoordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493),
        searchString: "400 Broad St Seattle WA"
    )
}
