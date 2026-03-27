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
    func clearsGRDBMirrorFiles() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL(), fallback: nil)
        let tile = VectorTile(tileX: 7, tileY: 8, zoom: 16)

        try service.storeFetchedTile(
            tile,
            parsedData: ["features": []],
            etag: "etag-clear",
            superCategories: [:]
        )

        #expect(service.clearCacheFiles())
        #expect(try service.tileFetchStatus(for: tile) == .missing)
        #expect(try service.cachedTileETag(for: tile).isEmpty)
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
        #expect(tracked.isEmpty)
        #expect(fallback.didStoreTile)
        #expect(fallback.didRefreshTile)
        #expect(fallback.didExpireTiles)
        #expect(fallback.didAskForStatus)
        #expect(fallback.didAskForETag)
        #expect(!fallback.didAskForTrackedTiles)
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
