//
//  GRDBSpatialCacheMaintenanceService.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import CoreLocation
import Foundation
import GRDB
import SSDataContracts
import SSGeo
import SSDataDomain
import SoundscapeIOSData

private enum GRDBSpatialCacheMirrorError: Error {
    case invalidTilePayload
    case invalidSuperCategories
}

private enum GRDBSpatialCacheLegacyFallback {
    static func allTileData() -> [TileData] {
        do {
            let cache = try RealmHelper.getCacheRealm()
            return Array(cache.objects(TileData.self))
        } catch {
            return []
        }
    }

    static func allCachedAddresses() -> [Address] {
        autoreleasepool {
            guard let cache = try? RealmHelper.getCacheRealm() else {
                RealmBackendSupportRuntime.logSpatialDataError("Address Object Search Error - Cannot get cache Realm")
                return []
            }

            return Array(cache.objects(Address.self))
        }
    }
}

private enum SpatialTilePayloadKind: String {
    case featureCollection
    case tileBody
}

private struct CachedSpatialTileMetadata {
    let etag: String
    let expiresAt: Date
}

struct ParsedSpatialTilePayload {
    let pointsOfInterest: [GDASpatialDataResultEntity]
    let roads: [GDASpatialDataResultEntity]
    let paths: [GDASpatialDataResultEntity]
    let intersections: [Intersection]
}

private struct SerializedLocalizedName: Codable {
    let language: String
    let value: String
}

private struct SerializedSpatialEntity: Codable {
    let key: String
    let lastSelectedDate: TimeInterval?
    let name: String
    let localizedNames: [SerializedLocalizedName]
    let nameTag: String
    let ref: String
    let superCategory: String
    let amenity: String
    let phone: String?
    let addressLine: String?
    let streetName: String?
    let roundabout: Bool
    let coordinatesJSON: String?
    let entrancesJSON: String?
    let dynamicURL: String?
    let dynamicData: String?
    let latitude: Double
    let longitude: Double
    let centroidLatitude: Double
    let centroidLongitude: Double

    init(entity: GDASpatialDataResultEntity) {
        key = entity.key
        lastSelectedDate = entity.lastSelectedDate?.timeIntervalSince1970
        name = entity.name
        localizedNames = entity.names.map {
            SerializedLocalizedName(language: $0.language, value: $0.string)
        }
        nameTag = entity.nameTag
        ref = entity.ref
        superCategory = entity.superCategory
        amenity = entity.amenity ?? ""
        phone = entity.phone
        addressLine = entity.addressLine
        streetName = entity.streetName
        roundabout = entity.roundabout
        coordinatesJSON = entity.coordinatesJson
        entrancesJSON = entity.entrancesJson
        dynamicURL = entity.dynamicURL
        dynamicData = entity.dynamicData
        latitude = entity.latitude
        longitude = entity.longitude
        centroidLatitude = entity.centroidLatitude
        centroidLongitude = entity.centroidLongitude
    }

    func reifiedEntity() -> GDASpatialDataResultEntity {
        let entity = GDASpatialDataResultEntity()
        entity.key = key
        entity.lastSelectedDate = lastSelectedDate.map(Date.init(timeIntervalSince1970:))
        entity.name = name
        for localizedName in localizedNames {
            entity.names.append(LocalizedString(language: localizedName.language, string: localizedName.value))
        }
        entity.nameTag = nameTag
        entity.ref = ref
        entity.superCategory = superCategory
        entity.amenity = amenity
        entity.phone = phone
        entity.addressLine = addressLine
        entity.streetName = streetName
        entity.roundabout = roundabout
        entity.coordinatesJson = coordinatesJSON
        entity.entrancesJson = entrancesJSON
        entity.dynamicURL = dynamicURL
        entity.dynamicData = dynamicData
        entity.latitude = latitude
        entity.longitude = longitude
        entity.centroidLatitude = centroidLatitude
        entity.centroidLongitude = centroidLongitude
        return entity
    }
}

private struct SerializedIntersection: Codable {
    let key: String
    let latitude: Double
    let longitude: Double
    let roadKeys: [String]

    init(intersection: Intersection) {
        key = intersection.key
        latitude = intersection.latitude
        longitude = intersection.longitude
        roadKeys = intersection.roadKeys
    }

    func reifiedIntersection() -> Intersection {
        let intersection = Intersection()
        intersection.key = key
        intersection.latitude = latitude
        intersection.longitude = longitude
        roadKeys.forEach(intersection.appendRoadID)
        return intersection
    }
}

private struct SerializedSpatialTileBody: Codable {
    let pointsOfInterest: [SerializedSpatialEntity]
    let roads: [SerializedSpatialEntity]
    let paths: [SerializedSpatialEntity]
    let intersections: [SerializedIntersection]

    init(tileData: TileData) {
        pointsOfInterest = tileData.pointOfInterestEntities.map(SerializedSpatialEntity.init(entity:))
        roads = tileData.roadEntities.map(SerializedSpatialEntity.init(entity:))
        paths = Array(tileData.paths).map(SerializedSpatialEntity.init(entity:))
        intersections = tileData.intersectionEntities.map(SerializedIntersection.init(intersection:))
    }

    var parsedPayload: ParsedSpatialTilePayload {
        ParsedSpatialTilePayload(
            pointsOfInterest: pointsOfInterest.map { $0.reifiedEntity() },
            roads: roads.map { $0.reifiedEntity() },
            paths: paths.map { $0.reifiedEntity() },
            intersections: intersections.map { $0.reifiedIntersection() }
        )
    }
}

enum SpatialTileSnapshotBuilder {
    static func parsedPayload(
        from json: [String: Any],
        superCategories: SuperCategories
    ) -> ParsedSpatialTilePayload {
        guard let featuresJSON = json["features"] as? [Any] else {
            return ParsedSpatialTilePayload(pointsOfInterest: [], roads: [], paths: [], intersections: [])
        }

        var pointsOfInterest: [GDASpatialDataResultEntity] = []
        var roads: [GDASpatialDataResultEntity] = []
        var paths: [GDASpatialDataResultEntity] = []
        var intersections: [Intersection] = []
        var entranceIDsByOwner: [String: [String]] = [:]

        for featureJSON in featuresJSON {
            guard let featureDictionary = featureJSON as? [String: Any],
                  let feature = GeoJsonFeature(json: featureDictionary, superCategories: superCategories) else {
                continue
            }

            switch feature.superCategory {
            case .roads:
                if let road = GDASpatialDataResultEntity(feature: feature) {
                    roads.append(road)
                }
            case .paths:
                if let path = GDASpatialDataResultEntity(feature: feature) {
                    paths.append(path)
                }

                if feature.isCrossing,
                   let (crossingStart, crossingEnd) = feature.decomposePathToStartAndEndCrossings(),
                   let startPOI = GDASpatialDataResultEntity(feature: crossingStart,
                                                             key: crossingStart.osmIds[0] + "-start"),
                   let endPOI = GDASpatialDataResultEntity(feature: crossingEnd,
                                                           key: crossingStart.osmIds[0] + "-end") {
                    pointsOfInterest.append(startPOI)
                    pointsOfInterest.append(endPOI)
                }
            case .intersections:
                intersections.append(Intersection(feature: feature))
            case .entranceLists:
                if feature.osmIds.count > 1 {
                    entranceIDsByOwner[feature.osmIds[0]] = Array(feature.osmIds.dropFirst())
                }
            default:
                if let pointOfInterest = GDASpatialDataResultEntity(feature: feature) {
                    pointsOfInterest.append(pointOfInterest)
                }
            }
        }

        for pointOfInterest in pointsOfInterest {
            guard let entranceIDs = entranceIDsByOwner[pointOfInterest.key] else {
                continue
            }

            do {
                let encodedEntranceIDs = try JSONSerialization.data(withJSONObject: entranceIDs)
                pointOfInterest.entrancesJson = String(data: encodedEntranceIDs, encoding: .utf8)
            } catch {
                RealmBackendSupportRuntime.logAppError("Unable to serialize POI entrance data")
            }
        }

        return ParsedSpatialTilePayload(
            pointsOfInterest: pointsOfInterest,
            roads: roads,
            paths: paths,
            intersections: intersections
        )
    }

    static func snapshot(
        tile: VectorTile,
        parsedData json: [String: Any],
        superCategories: SuperCategories
    ) -> SpatialDataTileSnapshot {
        let parsedPayload = parsedPayload(from: json, superCategories: superCategories)
        return SpatialDataTileSnapshot(
            tile: tile,
            pointsOfInterest: parsedPayload.pointsOfInterest,
            intersections: parsedPayload.intersections.map(\.readModel),
            roads: parsedPayload.roads
        )
    }
}

public struct GRDBSpatialCacheMaintenanceService: SpatialCacheMaintenanceService {
    private let databaseURL: URL
    private let fallback: (any SpatialCacheMaintenanceService)?

    public init(
        databaseURL: URL? = nil,
        fallback: (any SpatialCacheMaintenanceService)? = RealmSpatialCacheMaintenanceService()
    ) {
        self.databaseURL = databaseURL ?? Self.defaultDatabaseURL()
        self.fallback = fallback
    }

    @MainActor
    public func clearCacheFiles() -> Bool {
        let fallbackCleared = fallback?.clearCacheFiles() ?? true
        let grdbCleared = clearGRDBCacheFiles()
        return fallbackCleared && grdbCleared
    }

    @MainActor
    public func tileFetchStatus(for tile: VectorTile) throws -> SpatialCacheTileFetchStatus {
        if let metadata = try cachedTileMetadata(for: tile) {
            return metadata.expiresAt <= Date() ? .stale : .current
        }

        return try fallback?.tileFetchStatus(for: tile) ?? .missing
    }

    @MainActor
    public func storeFetchedTile(
        _ tile: VectorTile,
        parsedData json: [String: Any],
        etag: String,
        superCategories: SuperCategories
    ) throws {
        try fallback?.storeFetchedTile(tile, parsedData: json, etag: etag, superCategories: superCategories)

        do {
            try storeGRDBTile(tile, parsedData: json, etag: etag, superCategories: superCategories)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to mirror cached tile \(tile.quadKey) into GRDB: \(error)")
        }
    }

    @MainActor
    public func trackedTiles(
        at zoomLevel: UInt,
        destinationCoordinate: CLLocationCoordinate2D? = nil
    ) -> Set<VectorTile> {
        fallback?.trackedTiles(at: zoomLevel, destinationCoordinate: destinationCoordinate)
            ?? SpatialDataCache.trackedTiles(at: zoomLevel, destinationCoordinate: destinationCoordinate)
    }

    @MainActor
    public func refreshCachedTile(_ tile: VectorTile) throws {
        try fallback?.refreshCachedTile(tile)

        do {
            try updateGRDBTileExpiration(for: tile, expiresAt: Date(timeIntervalSinceNow: TileData.ttlLength))
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to refresh mirrored GRDB tile \(tile.quadKey): \(error)")
        }
    }

    @MainActor
    public func expireCachedTiles() throws {
        try fallback?.expireCachedTiles()

        do {
            try expireAllGRDBTiles()
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to expire mirrored GRDB tiles: \(error)")
        }
    }

    public func cachedTileETag(for tile: VectorTile) throws -> String {
        if let metadata = try cachedTileMetadata(for: tile) {
            return metadata.etag
        }

        return try fallback?.cachedTileETag(for: tile) ?? ""
    }

    func storeLegacyTileData(_ tileData: TileData) throws {
        let payloadJSON = try JSONEncoder().encode(SerializedSpatialTileBody(tileData: tileData))
        let encodedSuperCategories = try makeEncodedSuperCategories([:])
        let tile = tileData.tile
        let queue = try databaseQueue()

        try queue.write { db in
            try db.execute(
                sql: """
                INSERT INTO cached_spatial_tiles (
                    quadKey,
                    tileX,
                    tileY,
                    zoomLevel,
                    etag,
                    expiresAt,
                    payloadKind,
                    payloadJSON,
                    superCategoriesJSON
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(quadKey) DO UPDATE SET
                    tileX = excluded.tileX,
                    tileY = excluded.tileY,
                    zoomLevel = excluded.zoomLevel,
                    etag = excluded.etag,
                    expiresAt = excluded.expiresAt,
                    payloadKind = excluded.payloadKind,
                    payloadJSON = excluded.payloadJSON,
                    superCategoriesJSON = excluded.superCategoriesJSON
                """,
                arguments: [
                    tile.quadKey,
                    tile.x,
                    tile.y,
                    Int(tile.zoom),
                    tileData.etag,
                    tileData.ttl.timeIntervalSince1970,
                    SpatialTilePayloadKind.tileBody.rawValue,
                    payloadJSON,
                    encodedSuperCategories,
                ]
            )
        }
    }

    func mirroredTileSnapshotsByQuadKey(for tiles: [VectorTile]) throws -> [String: SpatialDataTileSnapshot] {
        guard !tiles.isEmpty else {
            return [:]
        }

        let placeholders = Array(repeating: "?", count: tiles.count).joined(separator: ", ")
        let quadKeys = tiles.map(\.quadKey)
        let queue = try databaseQueue()

        return try queue.read { db in
            let selectionDatesByKey = try pointOfInterestSelectionDatesByKey(db)
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT quadKey, tileX, tileY, zoomLevel, payloadKind, payloadJSON, superCategoriesJSON
                FROM cached_spatial_tiles
                WHERE quadKey IN (\(placeholders))
                """,
                arguments: StatementArguments(quadKeys)
            )

            var snapshotsByQuadKey: [String: SpatialDataTileSnapshot] = [:]
            snapshotsByQuadKey.reserveCapacity(rows.count)

            for row in rows {
                do {
                    let quadKey: String = row["quadKey"]
                    let tileX: Int = row["tileX"]
                    let tileY: Int = row["tileY"]
                    let zoomLevel: Int = row["zoomLevel"]
                    let payload = try decodedPayload(from: row, selectionDatesByKey: selectionDatesByKey)
                    let tile = VectorTile(tileX: tileX, tileY: tileY, zoom: UInt(zoomLevel))
                    snapshotsByQuadKey[quadKey] = SpatialDataTileSnapshot(
                        tile: tile,
                        pointsOfInterest: payload.pointsOfInterest,
                        intersections: payload.intersections.map(\.readModel),
                        roads: payload.roads
                    )
                } catch {
                    RealmBackendSupportRuntime.logAppError("Unable to decode mirrored GRDB tile snapshot: \(error)")
                }
            }

            return snapshotsByQuadKey
        }
    }

    func mirroredTileDataByQuadKey(for tiles: [VectorTile]) throws -> [String: TileData] {
        guard !tiles.isEmpty else {
            return [:]
        }

        let placeholders = Array(repeating: "?", count: tiles.count).joined(separator: ", ")
        let quadKeys = tiles.map(\.quadKey)
        let queue = try databaseQueue()

        return try queue.read { db in
            let selectionDatesByKey = try pointOfInterestSelectionDatesByKey(db)
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT quadKey, etag, expiresAt, payloadKind, payloadJSON, superCategoriesJSON
                FROM cached_spatial_tiles
                WHERE quadKey IN (\(placeholders))
                """,
                arguments: StatementArguments(quadKeys)
            )

            var tileDataByQuadKey: [String: TileData] = [:]
            tileDataByQuadKey.reserveCapacity(rows.count)

            for row in rows {
                do {
                    let quadKey: String = row["quadKey"]
                    let etag: String = row["etag"]
                    let expiresAtTimestamp: Double = row["expiresAt"]
                    let payload = try decodedPayload(from: row, selectionDatesByKey: selectionDatesByKey)
                    let tileData = TileData()
                    tileData.quadkey = quadKey
                    tileData.etag = etag
                    tileData.ttl = Date(timeIntervalSince1970: expiresAtTimestamp)
                    tileData.pois.append(objectsIn: payload.pointsOfInterest)
                    tileData.roads.append(objectsIn: payload.roads)
                    tileData.paths.append(objectsIn: payload.paths)
                    tileData.intersections.append(objectsIn: payload.intersections)
                    tileDataByQuadKey[quadKey] = tileData
                } catch {
                    RealmBackendSupportRuntime.logAppError("Unable to decode mirrored GRDB tile data: \(error)")
                }
            }

            return tileDataByQuadKey
        }
    }

    func mirroredTileFetchStatus(for tile: VectorTile) throws -> SpatialDataCache.TileFetchStatus? {
        guard let metadata = try cachedTileMetadata(for: tile) else {
            return nil
        }

        return metadata.expiresAt <= Date() ? .stale : .current
    }

    func mirroredCachedTileETag(for tile: VectorTile) throws -> String? {
        try cachedTileMetadata(for: tile)?.etag
    }

    func mirroredPointOfInterest(byKey key: String) throws -> POI? {
        for payload in try mirroredParsedTilePayloads() {
            if let pointOfInterest = (payload.pointsOfInterest + payload.roads + payload.paths).first(where: { $0.key == key }) {
                return pointOfInterest
            }
        }

        return nil
    }

    func mirroredEntities(matching predicate: NSPredicate) throws -> [GDASpatialDataResultEntity] {
        var entities: [GDASpatialDataResultEntity] = []
        var seenKeys: Set<String> = []

        for payload in try mirroredParsedTilePayloads() {
            for entity in payload.pointsOfInterest + payload.roads + payload.paths
            where predicate.evaluate(with: entity) && seenKeys.insert(entity.key).inserted {
                entities.append(entity)
            }
        }

        return entities
    }

    func mirroredIntersectionEntity(byKey key: String) throws -> Intersection? {
        for payload in try mirroredParsedTilePayloads() {
            if let intersection = payload.intersections.first(where: { $0.key == key }) {
                return intersection
            }
        }

        return nil
    }

    func mirroredIntersectionEntities(forRoadKey key: String) throws -> [Intersection] {
        var intersections: [Intersection] = []
        var seenKeys: Set<String> = []

        for payload in try mirroredParsedTilePayloads() {
            for intersection in payload.intersections
            where intersection.roadKeys.contains(key) && seenKeys.insert(intersection.key).inserted {
                intersections.append(intersection)
            }
        }

        return intersections
    }

    func mirroredRoad(byKey key: String) throws -> Road? {
        for payload in try mirroredParsedTilePayloads() {
            if let road = payload.roads.first(where: { $0.key == key }) {
                return road
            }
        }

        return nil
    }

    func mirroredIntersections(forRoadKey key: String) throws -> [SoundscapeIOSData.Intersection] {
        var intersectionsByKey: [String: SoundscapeIOSData.Intersection] = [:]

        for payload in try mirroredParsedTilePayloads() {
            for intersection in payload.intersections where intersection.roadKeys.contains(key) {
                intersectionsByKey[intersection.key] = intersection.readModel
            }
        }

        return Array(intersectionsByKey.values)
    }

    func mirroredIntersection(byKey key: String) throws -> SoundscapeIOSData.Intersection? {
        for payload in try mirroredParsedTilePayloads() {
            if let intersection = payload.intersections.first(where: { $0.key == key }) {
                return intersection.readModel
            }
        }

        return nil
    }

    func mirroredRoads(forIntersectionKey key: String) throws -> [Road] {
        let payloads = try mirroredParsedTilePayloads()
        let roadsByKey = Dictionary(uniqueKeysWithValues: payloads
            .flatMap(\.roads)
            .map { ($0.key, $0 as any Road) })

        guard let intersection = payloads
            .flatMap(\.intersections)
            .first(where: { $0.key == key }) else {
            return []
        }

        return intersection.roadKeys.compactMap { roadsByKey[$0] }
    }

    func resolvedPointOfInterest(
        byKey key: String,
        fallbackTileDataLookup: () -> [TileData] = GRDBSpatialCacheLegacyFallback.allTileData
    ) -> POI? {
        if let pointOfInterest = (try? mirroredPointOfInterest(byKey: key)).flatMap({ $0 }) {
            return pointOfInterest
        }

        let fallbackTileData = backfillAllFallbackTileDataToMirrorIfNeeded(
            fallbackTileDataLookup: fallbackTileDataLookup
        )

        if let mirroredPointOfInterest = (try? mirroredPointOfInterest(byKey: key)).flatMap({ $0 }) {
            return mirroredPointOfInterest
        }

        return fallbackEntity(byKey: key, from: fallbackTileData)
    }

    func resolvedCachedPointOfInterestEntities(
        matching predicate: NSPredicate,
        fallbackTileDataLookup: () -> [TileData] = GRDBSpatialCacheLegacyFallback.allTileData
    ) -> [GDASpatialDataResultEntity] {
        let initiallyMirroredEntities = (try? mirroredEntities(matching: predicate)) ?? []
        if !initiallyMirroredEntities.isEmpty {
            return initiallyMirroredEntities
        }

        let fallbackTileData = backfillAllFallbackTileDataToMirrorIfNeeded(
            fallbackTileDataLookup: fallbackTileDataLookup
        )
        let backfilledMirroredEntities = (try? self.mirroredEntities(matching: predicate)) ?? []
        if !backfilledMirroredEntities.isEmpty {
            return backfilledMirroredEntities
        }

        return fallbackEntities(matching: predicate, from: fallbackTileData)
    }

    func recentlySelectedPointsOfInterest() -> [POI] {
        resolvedCachedPointOfInterestEntities(
            matching: NSPredicate(format: "lastSelectedDate != NULL")
        )
        .sorted {
            ($0.lastSelectedDate ?? .distantPast) > ($1.lastSelectedDate ?? .distantPast)
        }
        .prefix(5)
        .map { $0 as any POI }
    }

    func resolvedRoad(
        byKey key: String,
        fallbackTileDataLookup: () -> [TileData] = GRDBSpatialCacheLegacyFallback.allTileData
    ) -> Road? {
        if let road = (try? mirroredRoad(byKey: key)).flatMap({ $0 }) {
            return road
        }

        let fallbackTileData = backfillAllFallbackTileDataToMirrorIfNeeded(
            fallbackTileDataLookup: fallbackTileDataLookup
        )

        if let mirroredRoad = (try? mirroredRoad(byKey: key)).flatMap({ $0 }) {
            return mirroredRoad
        }

        return fallbackRoadEntity(byKey: key, from: fallbackTileData)
    }

    func resolvedRoadCoordinates(
        forKey key: String,
        fallbackTileDataLookup: () -> [TileData] = GRDBSpatialCacheLegacyFallback.allTileData
    ) -> [CLLocationCoordinate2D]? {
        if let road = resolvedRoad(byKey: key, fallbackTileDataLookup: fallbackTileDataLookup) {
            return road.roadCoordinates
        }

        return nil
    }

    func resolvedRoadIsRoundabout(
        forKey key: String,
        fallbackTileDataLookup: () -> [TileData] = GRDBSpatialCacheLegacyFallback.allTileData
    ) -> Bool {
        resolvedRoad(byKey: key, fallbackTileDataLookup: fallbackTileDataLookup)?.isRoundabout ?? false
    }

    func resolvedRoadType(
        forKey key: String,
        fallbackTileDataLookup: () -> [TileData] = GRDBSpatialCacheLegacyFallback.allTileData
    ) -> String? {
        resolvedRoad(byKey: key, fallbackTileDataLookup: fallbackTileDataLookup)?.roadType ?? "road"
    }

    func resolvedIntersection(
        byKey key: String,
        fallbackTileDataLookup: () -> [TileData] = GRDBSpatialCacheLegacyFallback.allTileData
    ) -> SoundscapeIOSData.Intersection? {
        if let intersection = (try? mirroredIntersection(byKey: key)).flatMap({ $0 }) {
            return intersection
        }

        let fallbackTileData = backfillAllFallbackTileDataToMirrorIfNeeded(
            fallbackTileDataLookup: fallbackTileDataLookup
        )

        if let mirroredIntersection = (try? mirroredIntersection(byKey: key)).flatMap({ $0 }) {
            return mirroredIntersection
        }

        return fallbackTileData
            .flatMap(\.intersectionEntities)
            .first(where: { $0.key == key })?
            .readModel
    }

    func resolvedIntersections(
        forRoadKey roadKey: String,
        fallbackTileDataLookup: () -> [TileData] = GRDBSpatialCacheLegacyFallback.allTileData
    ) -> [SoundscapeIOSData.Intersection] {
        let initiallyMirroredIntersections = (try? mirroredIntersections(forRoadKey: roadKey)) ?? []
        if !initiallyMirroredIntersections.isEmpty {
            return initiallyMirroredIntersections
        }

        let fallbackTileData = backfillAllFallbackTileDataToMirrorIfNeeded(
            fallbackTileDataLookup: fallbackTileDataLookup
        )

        let backfilledMirroredIntersections = (try? self.mirroredIntersections(forRoadKey: roadKey)) ?? []
        if !backfilledMirroredIntersections.isEmpty {
            return backfilledMirroredIntersections
        }

        return fallbackTileData
            .flatMap(\.intersectionEntities)
            .filter { $0.roadKeys.contains(roadKey) }
            .map(\.readModel)
    }

    func resolvedRoads(
        forIntersectionKey key: String,
        fallbackTileDataLookup: () -> [TileData] = GRDBSpatialCacheLegacyFallback.allTileData
    ) -> [Road] {
        let initiallyMirroredRoads = (try? mirroredRoads(forIntersectionKey: key)) ?? []
        if !initiallyMirroredRoads.isEmpty {
            return initiallyMirroredRoads
        }

        let fallbackTileData = backfillAllFallbackTileDataToMirrorIfNeeded(
            fallbackTileDataLookup: fallbackTileDataLookup
        )

        let backfilledMirroredRoads = (try? self.mirroredRoads(forIntersectionKey: key)) ?? []
        if !backfilledMirroredRoads.isEmpty {
            return backfilledMirroredRoads
        }

        let fallbackRoadsByKey = Dictionary(uniqueKeysWithValues: fallbackTileData
            .flatMap(\.roadEntities)
            .map { ($0.key, $0 as any Road) })

        guard let intersection = fallbackTileData
            .flatMap(\.intersectionEntities)
            .first(where: { $0.key == key }) else {
            return []
        }

        return intersection.roadKeys.compactMap { fallbackRoadsByKey[$0] }
    }

    func resolvedAddress(
        byKey key: String,
        fallbackAddressesLookup: () -> [Address] = GRDBSpatialCacheLegacyFallback.allCachedAddresses
    ) -> Address? {
        if let address = (try? mirroredAddress(byKey: key)).flatMap({ $0 }) {
            return address
        }

        let fallbackAddresses = backfillAllFallbackCachedAddressesToMirrorIfNeeded(
            fallbackAddressesLookup: fallbackAddressesLookup
        )

        if let mirroredAddress = (try? mirroredAddress(byKey: key)).flatMap({ $0 }) {
            return mirroredAddress
        }

        return fallbackAddresses.first(where: { $0.key == key })
    }

    func resolvedCachedAddresses(
        matching predicate: NSPredicate,
        fallbackAddressesLookup: () -> [Address] = GRDBSpatialCacheLegacyFallback.allCachedAddresses
    ) -> [Address] {
        let initiallyMirroredAddresses = (try? mirroredAddresses(matching: predicate)) ?? []
        if !initiallyMirroredAddresses.isEmpty {
            return initiallyMirroredAddresses
        }

        let fallbackAddresses = backfillAllFallbackCachedAddressesToMirrorIfNeeded(
            fallbackAddressesLookup: fallbackAddressesLookup
        )

        let backfilledMirroredAddresses = (try? self.mirroredAddresses(matching: predicate)) ?? []
        if !backfilledMirroredAddresses.isEmpty {
            return backfilledMirroredAddresses
        }

        return fallbackAddresses.filter { predicate.evaluate(with: $0) }
    }

    func resolvedCachedAddressRecords(
        fallbackAddressesLookup: () -> [Address] = GRDBSpatialCacheLegacyFallback.allCachedAddresses
    ) -> [AddressCacheRecord] {
        let mirroredRecords = (try? mirroredCachedAddressRecords()) ?? []
        if !mirroredRecords.isEmpty {
            return mirroredRecords
        }

        let fallbackAddresses = backfillAllFallbackCachedAddressesToMirrorIfNeeded(
            fallbackAddressesLookup: fallbackAddressesLookup
        )

        let backfilledMirroredRecords = (try? mirroredCachedAddressRecords()) ?? []
        if !backfilledMirroredRecords.isEmpty {
            return backfilledMirroredRecords
        }

        return fallbackAddresses.map(Self.cachedAddressRecord(from:))
    }

    func resolvedTileData(
        for tiles: [VectorTile],
        fallbackTileDataLookup: () -> [TileData] = GRDBSpatialCacheLegacyFallback.allTileData
    ) -> [TileData] {
        guard !tiles.isEmpty else {
            return []
        }

        let initiallyMirroredTileDataByQuadKey = (try? mirroredTileDataByQuadKey(for: tiles)) ?? [:]
        let missingTiles = tiles.filter { initiallyMirroredTileDataByQuadKey[$0.quadKey] == nil }
        let fallbackTileData = missingTiles.isEmpty
            ? []
            : backfillAllFallbackTileDataToMirrorIfNeeded(fallbackTileDataLookup: fallbackTileDataLookup)
        let backfilledTileDataByQuadKey = (try? self.mirroredTileDataByQuadKey(for: missingTiles)) ?? [:]
        let missingQuadKeys = Set(missingTiles.map(\.quadKey))
        let fallbackTileDataByQuadKey = Dictionary(uniqueKeysWithValues: fallbackTileData
            .filter { missingQuadKeys.contains($0.tile.quadKey) }
            .map { ($0.tile.quadKey, $0) })

        return tiles.compactMap { tile in
            initiallyMirroredTileDataByQuadKey[tile.quadKey]
                ?? backfilledTileDataByQuadKey[tile.quadKey]
                ?? fallbackTileDataByQuadKey[tile.quadKey]
        }
    }

    func resolvedTileSnapshots(
        for tiles: [VectorTile],
        fallbackTileDataLookup: () -> [TileData] = GRDBSpatialCacheLegacyFallback.allTileData
    ) -> [SpatialDataTileSnapshot] {
        resolvedTileData(for: tiles, fallbackTileDataLookup: fallbackTileDataLookup).map(Self.snapshot(from:))
    }

    func storeCachedAddresses(_ addresses: [AddressCacheRecord]) throws {
        guard !addresses.isEmpty else {
            return
        }

        let queue = try databaseQueue()
        try queue.write { db in
            for record in addresses {
                try db.execute(
                    sql: """
                    INSERT INTO cached_addresses (
                        key,
                        lastSelectedDate,
                        name,
                        addressLine,
                        streetName,
                        subThoroughfare,
                        latitude,
                        longitude,
                        centroidLatitude,
                        centroidLongitude,
                        searchString
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(key) DO UPDATE SET
                        lastSelectedDate = excluded.lastSelectedDate,
                        name = excluded.name,
                        addressLine = excluded.addressLine,
                        streetName = excluded.streetName,
                        subThoroughfare = excluded.subThoroughfare,
                        latitude = excluded.latitude,
                        longitude = excluded.longitude,
                        centroidLatitude = excluded.centroidLatitude,
                        centroidLongitude = excluded.centroidLongitude,
                        searchString = excluded.searchString
                    """,
                    arguments: [
                        record.key,
                        record.lastSelectedDate?.timeIntervalSince1970,
                        record.name,
                        record.estimatedAddress?.addressLine,
                        record.estimatedAddress?.streetName,
                        record.estimatedAddress?.subThoroughfare,
                        record.coordinate.latitude,
                        record.coordinate.longitude,
                        record.centroidCoordinate.latitude,
                        record.centroidCoordinate.longitude,
                        record.searchString,
                    ]
                )
            }
        }
    }

    func mirroredAddress(byKey key: String) throws -> Address? {
        let queue = try databaseQueue()
        return try queue.read { db in
            try Row.fetchOne(
                db,
                sql: """
                SELECT key, lastSelectedDate, name, addressLine, streetName, subThoroughfare,
                       latitude, longitude, centroidLatitude, centroidLongitude, searchString
                FROM cached_addresses
                WHERE key = ?
                """,
                arguments: [key]
            ).map { row in
                Self.address(from: Self.cachedAddressRecord(from: row))
            }
        }
    }

    func mirroredAddresses(matching predicate: NSPredicate) throws -> [Address] {
        try mirroredCachedAddressRecords().compactMap { record in
            let address = Self.address(from: record)
            return predicate.evaluate(with: address) ? address : nil
        }
    }

    func mirroredCachedAddressRecords() throws -> [AddressCacheRecord] {
        let queue = try databaseQueue()
        return try queue.read { db in
            try Row.fetchAll(
                db,
                sql: """
                SELECT key, lastSelectedDate, name, addressLine, streetName, subThoroughfare,
                       latitude, longitude, centroidLatitude, centroidLongitude, searchString
                FROM cached_addresses
                ORDER BY key
                """
            ).map(Self.cachedAddressRecord(from:))
        }
    }

    func cachedEstimatedAddress(
        near coordinate: SSGeoCoordinate,
        maxDistanceMeters: Double
    ) throws -> EstimatedAddressReadData? {
        guard maxDistanceMeters >= 0 else {
            return nil
        }

        let queue = try databaseQueue()
        return try queue.read { db in
            try Row.fetchAll(
                db,
                sql: """
                SELECT latitude, longitude, addressLine, streetName, subThoroughfare
                FROM estimated_address_cache
                """
            )
            .compactMap { row -> (distance: Double, address: EstimatedAddressReadData)? in
                let cachedCoordinate = SSGeoCoordinate(
                    latitude: row["latitude"],
                    longitude: row["longitude"]
                )
                let distance = cachedCoordinate.distance(to: coordinate)
                guard distance <= maxDistanceMeters else {
                    return nil
                }

                return (
                    distance,
                    EstimatedAddressReadData(
                        addressLine: row["addressLine"],
                        streetName: row["streetName"],
                        subThoroughfare: row["subThoroughfare"]
                    )
                )
            }
            .min(by: { $0.distance < $1.distance })?
            .address
        }
    }

    func storeEstimatedAddress(
        _ estimatedAddress: EstimatedAddressReadData,
        near coordinate: SSGeoCoordinate
    ) throws {
        let queue = try databaseQueue()
        try queue.write { db in
            try db.execute(
                sql: """
                INSERT INTO estimated_address_cache (
                    latitude,
                    longitude,
                    addressLine,
                    streetName,
                    subThoroughfare,
                    createdAt
                ) VALUES (?, ?, ?, ?, ?, ?)
                """,
                arguments: [
                    coordinate.latitude,
                    coordinate.longitude,
                    estimatedAddress.addressLine,
                    estimatedAddress.streetName,
                    estimatedAddress.subThoroughfare,
                    Date().timeIntervalSince1970,
                ]
            )
        }
    }

    func storePointOfInterestSelectionDate(_ date: Date?, forKey key: String) throws {
        let queue = try databaseQueue()
        try queue.write { db in
            if let date {
                try db.execute(
                    sql: """
                    INSERT INTO cached_poi_selection_metadata (key, lastSelectedDate)
                    VALUES (?, ?)
                    ON CONFLICT(key) DO UPDATE SET
                        lastSelectedDate = excluded.lastSelectedDate
                    """,
                    arguments: [key, date.timeIntervalSince1970]
                )
            } else {
                try db.execute(
                    sql: """
                    DELETE FROM cached_poi_selection_metadata
                    WHERE key = ?
                    """,
                    arguments: [key]
                )
            }
        }
    }

    func persistPointOfInterestSelectionDate(
        _ date: Date = Date(),
        forKey key: String,
        fallbackTileDataLookup: () -> [TileData] = GRDBSpatialCacheLegacyFallback.allTileData
    ) throws -> POI? {
        if (try mirroredPointOfInterest(byKey: key)) == nil {
            _ = resolvedPointOfInterest(byKey: key, fallbackTileDataLookup: fallbackTileDataLookup)
        }

        try storePointOfInterestSelectionDate(date, forKey: key)
        return resolvedPointOfInterest(byKey: key, fallbackTileDataLookup: fallbackTileDataLookup)
    }

    func hasSeededLegacyFallbackTileData() throws -> Bool {
        try metadataFlag(forKey: "legacyFallbackTileDataSeeded")
    }

    func markLegacyFallbackTileDataSeeded() throws {
        try storeMetadataFlag(true, forKey: "legacyFallbackTileDataSeeded")
    }

    func hasSeededLegacyCachedAddresses() throws -> Bool {
        try metadataFlag(forKey: "legacyCachedAddressesSeeded")
    }

    func markLegacyCachedAddressesSeeded() throws {
        try storeMetadataFlag(true, forKey: "legacyCachedAddressesSeeded")
    }

    @discardableResult
    private func backfillAllFallbackCachedAddressesToMirrorIfNeeded(
        fallbackAddressesLookup: () -> [Address] = GRDBSpatialCacheLegacyFallback.allCachedAddresses
    ) -> [Address] {
        if (try? hasSeededLegacyCachedAddresses()) == true {
            return []
        }

        let fallbackAddresses = fallbackAddressesLookup()
        guard !fallbackAddresses.isEmpty else {
            return []
        }

        do {
            try storeCachedAddresses(fallbackAddresses.map(Self.cachedAddressRecord(from:)))
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to mirror fallback cached addresses into GRDB: \(error)")
        }

        do {
            try markLegacyCachedAddressesSeeded()
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to persist GRDB legacy cached-address seed state: \(error)")
        }

        return fallbackAddresses
    }

    @discardableResult
    private func backfillAllFallbackTileDataToMirrorIfNeeded(
        fallbackTileDataLookup: () -> [TileData] = GRDBSpatialCacheLegacyFallback.allTileData
    ) -> [TileData] {
        if (try? hasSeededLegacyFallbackTileData()) == true {
            return []
        }

        let fallbackTileData = fallbackTileDataLookup()
        guard !fallbackTileData.isEmpty else {
            return []
        }

        for tile in fallbackTileData {
            do {
                try storeLegacyTileData(tile)
            } catch {
                RealmBackendSupportRuntime.logAppError("Unable to mirror fallback cached tile \(tile.tile.quadKey) into GRDB: \(error)")
            }
        }

        do {
            try markLegacyFallbackTileDataSeeded()
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to persist GRDB legacy fallback seed state: \(error)")
        }

        return fallbackTileData
    }
}

private extension GRDBSpatialCacheMaintenanceService {
    static func snapshot(from tileData: TileData) -> SpatialDataTileSnapshot {
        SpatialDataTileSnapshot(
            tile: tileData.tile,
            pointsOfInterest: tileData.pointOfInterestEntities,
            intersections: tileData.intersectionEntities.map(\.readModel),
            roads: tileData.roadEntities
        )
    }

    func fallbackEntity(byKey key: String, from tileData: [TileData]) -> GDASpatialDataResultEntity? {
        for tile in tileData {
            if let entity = (tile.pointOfInterestEntities + tile.roadEntities + Array(tile.paths))
                .first(where: { $0.key == key }) {
                return entity
            }
        }

        return nil
    }

    func fallbackRoadEntity(byKey key: String, from tileData: [TileData]) -> GDASpatialDataResultEntity? {
        tileData
            .flatMap(\.roadEntities)
            .first(where: { $0.key == key })
    }

    func fallbackEntities(
        matching predicate: NSPredicate,
        from tileData: [TileData]
    ) -> [GDASpatialDataResultEntity] {
        var entities: [GDASpatialDataResultEntity] = []
        var seenKeys: Set<String> = []

        for tile in tileData {
            for entity in tile.pointOfInterestEntities + tile.roadEntities + Array(tile.paths)
            where predicate.evaluate(with: entity) && seenKeys.insert(entity.key).inserted {
                entities.append(entity)
            }
        }

        return entities
    }

    static func defaultDatabaseURL() -> URL {
        guard let cacheURL = RealmHelper.cacheConfig.fileURL else {
            return FileManager.default.temporaryDirectory.appendingPathComponent("soundscape-spatial-cache.sqlite")
        }

        return cacheURL.deletingPathExtension().appendingPathExtension("sqlite")
    }

    var sqliteSidecarFiles: [URL] {
        [
            databaseURL,
            URL(fileURLWithPath: databaseURL.path + "-shm"),
            URL(fileURLWithPath: databaseURL.path + "-wal"),
        ]
    }

    func databaseQueue() throws -> DatabaseQueue {
        try FileManager.default.createDirectory(
            at: databaseURL.deletingLastPathComponent(),
            withIntermediateDirectories: true,
            attributes: nil
        )

        let queue = try DatabaseQueue(path: databaseURL.path)
        var migrator = DatabaseMigrator()
        migrator.registerMigration("createSpatialCacheMirror") { db in
            try db.create(table: "cached_spatial_tiles", ifNotExists: true) { table in
                table.column("quadKey", .text).notNull().primaryKey()
                table.column("tileX", .integer).notNull()
                table.column("tileY", .integer).notNull()
                table.column("zoomLevel", .integer).notNull()
                table.column("etag", .text).notNull()
                table.column("expiresAt", .double).notNull()
                table.column("payloadKind", .text).notNull().defaults(to: SpatialTilePayloadKind.featureCollection.rawValue)
                table.column("payloadJSON", .blob).notNull()
                table.column("superCategoriesJSON", .blob).notNull()
            }
        }
        migrator.registerMigration("addSpatialCachePayloadKind") { db in
            let existingColumns = try db.columns(in: "cached_spatial_tiles").map(\.name)
            if existingColumns.contains("payloadKind") == false {
                try db.alter(table: "cached_spatial_tiles") { table in
                    table.add(column: "payloadKind", .text)
                        .notNull()
                        .defaults(to: SpatialTilePayloadKind.featureCollection.rawValue)
                }
            }
        }
        migrator.registerMigration("createCachedAddressMirror") { db in
            try db.create(table: "cached_addresses", ifNotExists: true) { table in
                table.column("key", .text).notNull().primaryKey()
                table.column("lastSelectedDate", .double)
                table.column("name", .text).notNull()
                table.column("addressLine", .text)
                table.column("streetName", .text)
                table.column("subThoroughfare", .text)
                table.column("latitude", .double).notNull()
                table.column("longitude", .double).notNull()
                table.column("centroidLatitude", .double).notNull()
                table.column("centroidLongitude", .double).notNull()
                table.column("searchString", .text)
            }
        }
        migrator.registerMigration("createCachedPOISelectionMetadataMirror") { db in
            try db.create(table: "cached_poi_selection_metadata", ifNotExists: true) { table in
                table.column("key", .text).notNull().primaryKey()
                table.column("lastSelectedDate", .double).notNull()
            }
        }
        migrator.registerMigration("createCacheMirrorMetadata") { db in
            try db.create(table: "cache_mirror_metadata", ifNotExists: true) { table in
                table.column("key", .text).notNull().primaryKey()
                table.column("value", .text).notNull()
            }
        }
        migrator.registerMigration("createEstimatedAddressCache") { db in
            try db.create(table: "estimated_address_cache", ifNotExists: true) { table in
                table.autoIncrementedPrimaryKey("id")
                table.column("latitude", .double).notNull()
                table.column("longitude", .double).notNull()
                table.column("addressLine", .text)
                table.column("streetName", .text)
                table.column("subThoroughfare", .text)
                table.column("createdAt", .double).notNull()
            }
        }
        try migrator.migrate(queue)
        return queue
    }

    func cachedTileMetadata(for tile: VectorTile) throws -> CachedSpatialTileMetadata? {
        let queue = try databaseQueue()
        return try queue.read { db in
            guard let row = try Row.fetchOne(
                db,
                sql: """
                SELECT etag, expiresAt
                FROM cached_spatial_tiles
                WHERE quadKey = ?
                """,
                arguments: [tile.quadKey]
            ) else {
                return nil
            }

            let etag: String = row["etag"]
            let expiresAtTimestamp: Double = row["expiresAt"]
            return CachedSpatialTileMetadata(
                etag: etag,
                expiresAt: Date(timeIntervalSince1970: expiresAtTimestamp)
            )
        }
    }

    func metadataFlag(forKey key: String) throws -> Bool {
        let queue = try databaseQueue()
        return try queue.read { db in
            guard let row = try Row.fetchOne(
                db,
                sql: """
                SELECT value
                FROM cache_mirror_metadata
                WHERE key = ?
                """,
                arguments: [key]
            ) else {
                return false
            }

            let value: String = row["value"]
            return value == "true"
        }
    }

    func storeMetadataFlag(_ value: Bool, forKey key: String) throws {
        let queue = try databaseQueue()
        try queue.write { db in
            try db.execute(
                sql: """
                INSERT INTO cache_mirror_metadata (key, value)
                VALUES (?, ?)
                ON CONFLICT(key) DO UPDATE SET
                    value = excluded.value
                """,
                arguments: [key, value ? "true" : "false"]
            )
        }
    }

    func storeGRDBTile(
        _ tile: VectorTile,
        parsedData json: [String: Any],
        etag: String,
        superCategories: SuperCategories
    ) throws {
        guard JSONSerialization.isValidJSONObject(json) else {
            throw GRDBSpatialCacheMirrorError.invalidTilePayload
        }

        let payloadJSON = try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
        let encodedSuperCategories = try makeEncodedSuperCategories(superCategories)
        let expiresAtTimestamp = Date(timeIntervalSinceNow: TileData.ttlLength).timeIntervalSince1970
        let queue = try databaseQueue()

        try queue.write { db in
            try db.execute(
                sql: """
                INSERT INTO cached_spatial_tiles (
                    quadKey,
                    tileX,
                    tileY,
                    zoomLevel,
                    etag,
                    expiresAt,
                    payloadKind,
                    payloadJSON,
                    superCategoriesJSON
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(quadKey) DO UPDATE SET
                    tileX = excluded.tileX,
                    tileY = excluded.tileY,
                    zoomLevel = excluded.zoomLevel,
                    etag = excluded.etag,
                    expiresAt = excluded.expiresAt,
                    payloadKind = excluded.payloadKind,
                    payloadJSON = excluded.payloadJSON,
                    superCategoriesJSON = excluded.superCategoriesJSON
                """,
                arguments: [
                    tile.quadKey,
                    tile.x,
                    tile.y,
                    Int(tile.zoom),
                    etag,
                    expiresAtTimestamp,
                    SpatialTilePayloadKind.featureCollection.rawValue,
                    payloadJSON,
                    encodedSuperCategories,
                ]
            )
        }
    }

    func updateGRDBTileExpiration(for tile: VectorTile, expiresAt: Date) throws {
        let queue = try databaseQueue()
        try queue.write { db in
            try db.execute(
                sql: """
                UPDATE cached_spatial_tiles
                SET expiresAt = ?
                WHERE quadKey = ?
                """,
                arguments: [expiresAt.timeIntervalSince1970, tile.quadKey]
            )
        }
    }

    func expireAllGRDBTiles() throws {
        let queue = try databaseQueue()
        try queue.write { db in
            try db.execute(
                sql: """
                UPDATE cached_spatial_tiles
                SET expiresAt = ?
                """,
                arguments: [Date(timeIntervalSinceNow: -1).timeIntervalSince1970]
            )
        }
    }

    func clearGRDBCacheFiles() -> Bool {
        var failed = false

        for url in sqliteSidecarFiles {
            guard FileManager.default.fileExists(atPath: url.path) else {
                continue
            }

            do {
                try FileManager.default.removeItem(at: url)
            } catch {
                failed = true
            }
        }

        return !failed
    }

    func makeEncodedSuperCategories(_ superCategories: SuperCategories) throws -> Data {
        let encoded = Dictionary(uniqueKeysWithValues: superCategories.map { key, values in
            (key.rawValue, Array(values).sorted())
        })

        guard JSONSerialization.isValidJSONObject(encoded) else {
            throw GRDBSpatialCacheMirrorError.invalidSuperCategories
        }

        return try JSONSerialization.data(withJSONObject: encoded, options: [.sortedKeys])
    }

    func decodeSuperCategories(from data: Data) throws -> SuperCategories {
        guard let encoded = try JSONSerialization.jsonObject(with: data) as? [String: [String]] else {
            throw GRDBSpatialCacheMirrorError.invalidSuperCategories
        }

        var superCategories: SuperCategories = [:]
        for (rawValue, values) in encoded {
            guard let category = SuperCategory(rawValue: rawValue) else {
                continue
            }

            superCategories[category] = Set(values)
        }

        return superCategories
    }

    func mirroredParsedTilePayloads() throws -> [ParsedSpatialTilePayload] {
        let queue = try databaseQueue()

        return try queue.read { db in
            let selectionDatesByKey = try pointOfInterestSelectionDatesByKey(db)
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT payloadKind, payloadJSON, superCategoriesJSON
                FROM cached_spatial_tiles
                """
            )

            return rows.compactMap { row in
                do {
                    return try decodedPayload(from: row, selectionDatesByKey: selectionDatesByKey)
                } catch {
                    RealmBackendSupportRuntime.logAppError("Unable to decode mirrored GRDB tile payload: \(error)")
                    return nil
                }
            }
        }
    }

    func decodedPayload(from row: Row,
                        selectionDatesByKey: [String: Date]) throws -> ParsedSpatialTilePayload {
        let payloadJSONData: Data = row["payloadJSON"]
        let payloadKindRawValue: String = row["payloadKind"]
        let payloadKind = SpatialTilePayloadKind(rawValue: payloadKindRawValue) ?? .featureCollection

        let payload: ParsedSpatialTilePayload
        switch payloadKind {
        case .featureCollection:
            let superCategoriesData: Data = row["superCategoriesJSON"]
            guard let payloadJSON = try JSONSerialization.jsonObject(with: payloadJSONData) as? [String: Any] else {
                throw GRDBSpatialCacheMirrorError.invalidTilePayload
            }

            let superCategories = try decodeSuperCategories(from: superCategoriesData)
            payload = SpatialTileSnapshotBuilder.parsedPayload(from: payloadJSON, superCategories: superCategories)
        case .tileBody:
            payload = try JSONDecoder().decode(SerializedSpatialTileBody.self, from: payloadJSONData).parsedPayload
        }

        Self.applyPointOfInterestSelectionDates(selectionDatesByKey, to: payload)
        return payload
    }

    func pointOfInterestSelectionDatesByKey(_ db: Database) throws -> [String: Date] {
        try Row.fetchAll(
            db,
            sql: """
            SELECT key, lastSelectedDate
            FROM cached_poi_selection_metadata
            """
        ).reduce(into: [:]) { partialResult, row in
            let key: String = row["key"]
            let timestamp: Double = row["lastSelectedDate"]
            partialResult[key] = Date(timeIntervalSince1970: timestamp)
        }
    }

    static func applyPointOfInterestSelectionDates(_ selectionDatesByKey: [String: Date],
                                                   to payload: ParsedSpatialTilePayload) {
        for entity in payload.pointsOfInterest + payload.roads + payload.paths {
            entity.lastSelectedDate = selectionDatesByKey[entity.key]
        }
    }

    static func cachedAddressRecord(from row: Row) -> AddressCacheRecord {
        let lastSelectedDateTimestamp: Double? = row["lastSelectedDate"]
        let addressLine: String? = row["addressLine"]
        let streetName: String? = row["streetName"]
        let subThoroughfare: String? = row["subThoroughfare"]

        return AddressCacheRecord(
            key: row["key"],
            lastSelectedDate: lastSelectedDateTimestamp.map(Date.init(timeIntervalSince1970:)),
            name: row["name"],
            estimatedAddress: EstimatedAddressReadData(
                addressLine: addressLine,
                streetName: streetName,
                subThoroughfare: subThoroughfare
            ),
            coordinate: SSGeoCoordinate(latitude: row["latitude"], longitude: row["longitude"]),
            centroidCoordinate: SSGeoCoordinate(
                latitude: row["centroidLatitude"],
                longitude: row["centroidLongitude"]
            ),
            searchString: row["searchString"]
        )
    }

    static func cachedAddressRecord(from address: Address) -> AddressCacheRecord {
        AddressCacheRecord(
            key: address.key,
            lastSelectedDate: address.lastSelectedDate,
            name: address.name,
            estimatedAddress: EstimatedAddressReadData(
                addressLine: address.addressLine,
                streetName: address.streetName,
                subThoroughfare: nil
            ),
            coordinate: SSGeoCoordinate(latitude: address.latitude, longitude: address.longitude),
            centroidCoordinate: SSGeoCoordinate(
                latitude: address.centroidLatitude,
                longitude: address.centroidLongitude
            ),
            searchString: address.searchString
        )
    }

    static func address(from record: AddressCacheRecord) -> Address {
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
        return address
    }
}
