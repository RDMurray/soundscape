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
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL())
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
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL())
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
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL())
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
    func reportsMissingTileWhenGRDBMirrorHasNoTile() throws {
        let service = GRDBSpatialCacheMaintenanceService(databaseURL: makeDatabaseURL())
        let tile = VectorTile(tileX: 3, tileY: 4, zoom: 16)

        let status = try service.tileFetchStatus(for: tile)
        let etag = try service.cachedTileETag(for: tile)
        let tracked = service.trackedTiles(at: 16, destinationCoordinate: nil)

        #expect(status == .missing)
        #expect(etag.isEmpty)
        #expect(tracked.isEmpty)
    }
}

private func makeDatabaseURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("sqlite")
}
