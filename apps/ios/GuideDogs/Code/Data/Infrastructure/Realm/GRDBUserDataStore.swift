//
//  GRDBUserDataStore.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import GRDB
import SSDataContracts
import SSDataDomain
import SSGeo

public final class GRDBUserDataStore {
    private enum MetadataKey {
        static let realmUserDataImported = "realm_user_data_imported"
    }

    let databaseURL: URL
    private let queue: DatabaseQueue
    private let realmUserDataLoader: () throws -> (references: [ReferenceEntity], routes: [Route])

    @MainActor
    public convenience init(databaseURL: URL? = nil) throws {
        try self.init(databaseURL: databaseURL, realmUserDataLoader: Self.loadRealmUserData)
    }

    init(
        databaseURL: URL? = nil,
        realmUserDataLoader: @escaping () throws -> (references: [ReferenceEntity], routes: [Route])
    ) throws {
        self.databaseURL = databaseURL ?? Self.defaultDatabaseURL()
        self.realmUserDataLoader = realmUserDataLoader
        try FileManager.default.createDirectory(
            at: self.databaseURL.deletingLastPathComponent(),
            withIntermediateDirectories: true,
            attributes: nil
        )
        queue = try DatabaseQueue(path: self.databaseURL.path)
        try Self.migrator.migrate(queue)
    }

    static func defaultDatabaseURL() -> URL {
        guard let databaseURL = RealmHelper.databaseConfig.fileURL else {
            return FileManager.default.temporaryDirectory.appendingPathComponent("soundscape.sqlite")
        }

        return databaseURL.deletingPathExtension().appendingPathExtension("sqlite")
    }

    @discardableResult
    @MainActor
    public func importRealmUserDataIfNeeded() throws -> Bool {
        guard try metadataValue(forKey: MetadataKey.realmUserDataImported) != "1" else {
            return false
        }

        let loadedUserData = try realmUserDataLoader()

        try queue.write { db in
            for reference in loadedUserData.references {
                try persistReference(reference, in: db)
            }

            for route in loadedUserData.routes {
                try persistRoute(route, in: db)
            }

            try setMetadataValue("1", forKey: MetadataKey.realmUserDataImported, in: db)
        }

        return true
    }

    func routes() throws -> [Route] {
        try queue.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT id, name, routeDescription, firstWaypointLatitude, firstWaypointLongitude,
                       isNew, createdDate, lastUpdatedDate, lastSelectedDate, reversedRouteId
                FROM routes
                """
            )
            let routeIDs = rows.map { row in
                row["id"] as String
            }
            let waypointsByRouteID = try fetchWaypointsByRouteID(routeIDs: routeIDs, from: db)

            return try rows.map { row in
                try route(from: row, waypoints: waypointsByRouteID[row["id"] as String] ?? [])
            }
        }
    }

    func route(byID id: String) throws -> Route? {
        try queue.read { db in
            guard let row = try Row.fetchOne(
                db,
                sql: """
                SELECT id, name, routeDescription, firstWaypointLatitude, firstWaypointLongitude,
                       isNew, createdDate, lastUpdatedDate, lastSelectedDate, reversedRouteId
                FROM routes
                WHERE id = ?
                """,
                arguments: [id]
            ) else {
                return nil
            }

            let waypoints = try fetchWaypoints(routeID: id, from: db)
            return try route(from: row, waypoints: waypoints)
        }
    }

    func route(named name: String) throws -> Route? {
        try queue.read { db in
            guard let row = try Row.fetchOne(
                db,
                sql: """
                SELECT id, name, routeDescription, firstWaypointLatitude, firstWaypointLongitude,
                       isNew, createdDate, lastUpdatedDate, lastSelectedDate, reversedRouteId
                FROM routes
                WHERE name = ?
                LIMIT 1
                """,
                arguments: [name]
            ) else {
                return nil
            }

            let routeID: String = row["id"]
            return try route(from: row, waypoints: fetchWaypoints(routeID: routeID, from: db))
        }
    }

    func routes(containingMarkerID markerID: String) throws -> [Route] {
        try queue.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT DISTINCT r.id, r.name, r.routeDescription, r.firstWaypointLatitude, r.firstWaypointLongitude,
                                r.isNew, r.createdDate, r.lastUpdatedDate, r.lastSelectedDate, r.reversedRouteId
                FROM routes r
                INNER JOIN route_waypoints w ON w.routeID = r.id
                WHERE w.markerId = ?
                """,
                arguments: [markerID]
            )
            let routeIDs = rows.map { $0["id"] as String }
            let waypointsByRouteID = try fetchWaypointsByRouteID(routeIDs: routeIDs, from: db)

            return try rows.map { row in
                try route(from: row, waypoints: waypointsByRouteID[row["id"] as String] ?? [])
            }
        }
    }

    func routeNames(containingMarkerID markerID: String) throws -> [String] {
        try queue.read { db in
            try String.fetchAll(
                db,
                sql: """
                SELECT DISTINCT r.name
                FROM routes r
                INNER JOIN route_waypoints w ON w.routeID = r.id
                WHERE w.markerId = ?
                ORDER BY r.name COLLATE NOCASE ASC
                """,
                arguments: [markerID]
            )
        }
    }

    func persistRoute(_ route: Route) throws {
        try queue.write { db in
            try persistRoute(route, in: db)
        }
    }

    func deleteRoute(id: String) throws -> Route? {
        try queue.write { db in
            guard let existing = try routeRow(byID: id, from: db) else {
                return nil
            }

            let route = try route(from: existing, waypoints: fetchWaypoints(routeID: id, from: db))

            if let reversedRouteID = route.reversedRouteId {
                try db.execute(
                    sql: """
                    UPDATE routes
                    SET reversedRouteId = NULL, lastUpdatedDate = ?, lastSelectedDate = ?
                    WHERE id = ?
                    """,
                    arguments: [Date().timeIntervalSince1970, Date().timeIntervalSince1970, reversedRouteID]
                )
            }

            try db.execute(sql: "DELETE FROM route_waypoints WHERE routeID = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM routes WHERE id = ?", arguments: [id])
            return route
        }
    }

    func markRouteSelected(id: String, at date: Date) throws -> Route? {
        try queue.write { db in
            try db.execute(
                sql: "UPDATE routes SET lastSelectedDate = ? WHERE id = ?",
                arguments: [date.timeIntervalSince1970, id]
            )

            guard let row = try routeRow(byID: id, from: db) else {
                return nil
            }

            return try route(from: row, waypoints: fetchWaypoints(routeID: id, from: db))
        }
    }

    func clearNewRoutes() throws {
        try queue.write { db in
            try db.execute(sql: "UPDATE routes SET isNew = 0 WHERE isNew = 1")
        }
    }

    func referenceEntities() throws -> [ReferenceEntity] {
        try queue.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT id, entityKey, lastUpdatedDate, lastSelectedDate, isNew, isTemp,
                       latitude, longitude, nickname, estimatedAddress, annotation
                FROM reference_entities
                """
            )

            return rows.map(referenceEntity(from:))
        }
    }

    func referenceEntity(byID id: String) throws -> ReferenceEntity? {
        try queue.read { db in
            try referenceEntityRow(byID: id, from: db).map(referenceEntity(from:))
        }
    }

    func referenceEntity(byEntityKey key: String) throws -> ReferenceEntity? {
        try queue.read { db in
            try Row.fetchOne(
                db,
                sql: """
                SELECT id, entityKey, lastUpdatedDate, lastSelectedDate, isNew, isTemp,
                       latitude, longitude, nickname, estimatedAddress, annotation
                FROM reference_entities
                WHERE entityKey = ?
                LIMIT 1
                """,
                arguments: [key]
            ).map(referenceEntity(from:))
        }
    }

    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) throws -> ReferenceEntity? {
        try queue.read { db in
            try Row.fetchOne(
                db,
                sql: """
                SELECT id, entityKey, lastUpdatedDate, lastSelectedDate, isNew, isTemp,
                       latitude, longitude, nickname, estimatedAddress, annotation
                FROM reference_entities
                WHERE latitude = ? AND longitude = ?
                LIMIT 1
                """,
                arguments: [coordinate.latitude, coordinate.longitude]
            ).map(referenceEntity(from:))
        }
    }

    func referenceEntity(byGenericLocation location: GenericLocation) throws -> ReferenceEntity? {
        try queue.read { db in
            try Row.fetchOne(
                db,
                sql: """
                SELECT id, entityKey, lastUpdatedDate, lastSelectedDate, isNew, isTemp,
                       latitude, longitude, nickname, estimatedAddress, annotation
                FROM reference_entities
                WHERE entityKey IS NULL AND latitude = ? AND longitude = ?
                LIMIT 1
                """,
                arguments: [location.latitude, location.longitude]
            ).map(referenceEntity(from:))
        }
    }

    func referenceEntities(
        near coordinate: SSGeoCoordinate,
        rangeMeters: Double,
        isTemp: Bool? = false
    ) throws -> [ReferenceEntity] {
        let latitudeDelta = rangeMeters / 111_320.0
        let cosLatitude = max(cos(coordinate.latitude * .pi / 180.0), 0.01)
        let longitudeDelta = rangeMeters / (111_320.0 * cosLatitude)
        let minimumLatitude = coordinate.latitude - latitudeDelta
        let maximumLatitude = coordinate.latitude + latitudeDelta
        let minimumLongitude = coordinate.longitude - longitudeDelta
        let maximumLongitude = coordinate.longitude + longitudeDelta

        return try queue.read { db in
            let rows: [Row]
            if let isTemp {
                rows = try Row.fetchAll(
                    db,
                    sql: """
                    SELECT id, entityKey, lastUpdatedDate, lastSelectedDate, isNew, isTemp,
                           latitude, longitude, nickname, estimatedAddress, annotation
                    FROM reference_entities
                    WHERE latitude BETWEEN ? AND ?
                      AND longitude BETWEEN ? AND ?
                      AND isTemp = ?
                    """,
                    arguments: [
                        minimumLatitude,
                        maximumLatitude,
                        minimumLongitude,
                        maximumLongitude,
                        isTemp ? 1 : 0,
                    ]
                )
            } else {
                rows = try Row.fetchAll(
                    db,
                    sql: """
                    SELECT id, entityKey, lastUpdatedDate, lastSelectedDate, isNew, isTemp,
                           latitude, longitude, nickname, estimatedAddress, annotation
                    FROM reference_entities
                    WHERE latitude BETWEEN ? AND ?
                      AND longitude BETWEEN ? AND ?
                    """,
                    arguments: [
                        minimumLatitude,
                        maximumLatitude,
                        minimumLongitude,
                        maximumLongitude,
                    ]
                )
            }

            return rows
                .map(referenceEntity(from:))
                .filter {
                    SSGeoMath.distanceMeters(from: coordinate, to: $0.coordinate) <= rangeMeters
                }
        }
    }

    func genericLocations(
        near location: SSGeoLocation,
        rangeMeters: Double?
    ) throws -> [POI] {
        let searchRange = rangeMeters ?? SpatialDataDefaults.cacheDistance
        return try referenceEntities(near: location.coordinate, rangeMeters: searchRange, isTemp: false)
            .filter { !$0.isTemp && $0.entityKey == nil }
            .map(GenericLocation.init(ref:))
    }

    func referenceMetadata(byID id: String) throws -> ReferenceReadMetadata? {
        try queue.read { db in
            guard let row = try Row.fetchOne(
                db,
                sql: """
                SELECT id, lastUpdatedDate
                FROM reference_entities
                WHERE id = ?
                LIMIT 1
                """,
                arguments: [id]
            ) else {
                return nil
            }

            let lastUpdatedTimestamp: Double? = row["lastUpdatedDate"]
            return ReferenceReadMetadata(
                id: row["id"],
                lastUpdatedDate: lastUpdatedTimestamp.map(Date.init(timeIntervalSince1970:))
            )
        }
    }

    func persistReference(_ reference: ReferenceEntity) throws {
        try queue.write { db in
            try persistReference(reference, in: db)
        }
    }

    func deleteReference(id: String) throws -> ReferenceEntity? {
        try queue.write { db in
            guard let row = try referenceEntityRow(byID: id, from: db) else {
                return nil
            }

            let entity = referenceEntity(from: row)
            try db.execute(sql: "DELETE FROM reference_entities WHERE id = ?", arguments: [id])
            return entity
        }
    }

    func markReferenceSelected(id: String, at date: Date) throws -> ReferenceEntity? {
        try queue.write { db in
            try db.execute(
                sql: "UPDATE reference_entities SET lastSelectedDate = ? WHERE id = ?",
                arguments: [date.timeIntervalSince1970, id]
            )

            guard let row = try referenceEntityRow(byID: id, from: db) else {
                return nil
            }

            return referenceEntity(from: row)
        }
    }

    func setReferenceTemporary(id: String, temporary: Bool) throws -> ReferenceEntity? {
        try queue.write { db in
            guard let existing = try referenceEntityRow(byID: id, from: db) else {
                return nil
            }

            let previousIsTemp = (existing["isTemp"] as Int64) != 0
            let isNew = previousIsTemp && !temporary

            try db.execute(
                sql: """
                UPDATE reference_entities
                SET isTemp = ?, isNew = ?
                WHERE id = ?
                """,
                arguments: [temporary ? 1 : 0, isNew ? 1 : 0, id]
            )

            guard let updated = try referenceEntityRow(byID: id, from: db) else {
                return nil
            }

            return referenceEntity(from: updated)
        }
    }

    func removeAllReferenceEntities() throws -> [String] {
        try queue.write { db in
            let ids = try String.fetchAll(db, sql: "SELECT id FROM reference_entities")
            try db.execute(sql: "DELETE FROM reference_entities")
            return ids
        }
    }

    func removeTemporaryReferenceEntities() throws {
        try queue.write { db in
            try db.execute(sql: "DELETE FROM reference_entities WHERE isTemp = 1")
        }
    }

    func clearNewReferences() throws {
        try queue.write { db in
            try db.execute(sql: "UPDATE reference_entities SET isNew = 0 WHERE isNew = 1")
        }
    }

    func metadataValue(forKey key: String) throws -> String? {
        try queue.read { db in
            try String.fetchOne(
                db,
                sql: "SELECT value FROM metadata WHERE key = ?",
                arguments: [key]
            )
        }
    }

    private static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("createMetadata") { db in
            try db.create(table: "metadata", ifNotExists: true) { table in
                table.column("key", .text).notNull().primaryKey()
                table.column("value", .text).notNull()
            }
        }

        migrator.registerMigration("createRoutes") { db in
            try db.create(table: "routes", ifNotExists: true) { table in
                table.column("id", .text).notNull().primaryKey()
                table.column("name", .text).notNull()
                table.column("routeDescription", .text)
                table.column("firstWaypointLatitude", .double)
                table.column("firstWaypointLongitude", .double)
                table.column("isNew", .integer).notNull()
                table.column("createdDate", .double).notNull()
                table.column("lastUpdatedDate", .double).notNull()
                table.column("lastSelectedDate", .double).notNull()
                table.column("reversedRouteId", .text)
            }

            try db.create(table: "route_waypoints", ifNotExists: true) { table in
                table.column("routeID", .text).notNull()
                    .indexed()
                    .references("routes", column: "id", onDelete: .cascade)
                table.column("waypointIndex", .integer).notNull()
                table.column("markerId", .text).notNull().indexed()
                table.primaryKey(["routeID", "waypointIndex"])
            }
        }

        migrator.registerMigration("createReferenceEntities") { db in
            try db.create(table: "reference_entities", ifNotExists: true) { table in
                table.column("id", .text).notNull().primaryKey()
                table.column("entityKey", .text).indexed()
                table.column("lastUpdatedDate", .double)
                table.column("lastSelectedDate", .double)
                table.column("isNew", .integer).notNull()
                table.column("isTemp", .integer).notNull()
                table.column("latitude", .double).notNull()
                table.column("longitude", .double).notNull()
                table.column("nickname", .text)
                table.column("estimatedAddress", .text)
                table.column("annotation", .text)
            }

            try db.create(index: "reference_entities_coordinate_idx",
                          on: "reference_entities",
                          columns: ["latitude", "longitude"],
                          ifNotExists: true)
        }

        return migrator
    }

    @MainActor
    private static func loadRealmUserData() throws -> (references: [ReferenceEntity], routes: [Route]) {
        let database = try RealmHelper.getDatabaseRealm()
        return (
            references: database.objects(RealmReferenceEntity.self).map { $0.domainEntity },
            routes: database.objects(RealmRoute.self).map { $0.domainModel }
        )
    }

    private func routeRow(byID id: String, from db: Database) throws -> Row? {
        try Row.fetchOne(
            db,
            sql: """
            SELECT id, name, routeDescription, firstWaypointLatitude, firstWaypointLongitude,
                   isNew, createdDate, lastUpdatedDate, lastSelectedDate, reversedRouteId
            FROM routes
            WHERE id = ?
            LIMIT 1
            """,
            arguments: [id]
        )
    }

    private func referenceEntityRow(byID id: String, from db: Database) throws -> Row? {
        try Row.fetchOne(
            db,
            sql: """
            SELECT id, entityKey, lastUpdatedDate, lastSelectedDate, isNew, isTemp,
                   latitude, longitude, nickname, estimatedAddress, annotation
            FROM reference_entities
            WHERE id = ?
            LIMIT 1
            """,
            arguments: [id]
        )
    }

    private func fetchWaypoints(routeID: String, from db: Database) throws -> [RouteWaypoint] {
        try Row.fetchAll(
            db,
            sql: """
            SELECT waypointIndex, markerId
            FROM route_waypoints
            WHERE routeID = ?
            ORDER BY waypointIndex ASC
            """,
            arguments: [routeID]
        ).map { row in
            RouteWaypoint(
                index: row["waypointIndex"],
                markerId: row["markerId"],
                importedReferenceEntity: nil
            )
        }
    }

    private func fetchWaypointsByRouteID(routeIDs: [String], from db: Database) throws -> [String: [RouteWaypoint]] {
        guard !routeIDs.isEmpty else {
            return [:]
        }

        let placeholders = Array(repeating: "?", count: routeIDs.count).joined(separator: ", ")
        let rows = try Row.fetchAll(
            db,
            sql: """
            SELECT routeID, waypointIndex, markerId
            FROM route_waypoints
            WHERE routeID IN (\(placeholders))
            ORDER BY routeID ASC, waypointIndex ASC
            """,
            arguments: StatementArguments(routeIDs)
        )

        var grouped: [String: [RouteWaypoint]] = [:]
        for row in rows {
            let routeID: String = row["routeID"]
            grouped[routeID, default: []].append(
                RouteWaypoint(
                    index: row["waypointIndex"],
                    markerId: row["markerId"],
                    importedReferenceEntity: nil
                )
            )
        }
        return grouped
    }

    private func route(from row: Row, waypoints: [RouteWaypoint]) throws -> Route {
        let createdTimestamp: Double = row["createdDate"]
        let updatedTimestamp: Double = row["lastUpdatedDate"]
        let selectedTimestamp: Double = row["lastSelectedDate"]
        let isNewFlag: Int64 = row["isNew"]

        return Route(
            id: row["id"],
            name: row["name"],
            routeDescription: row["routeDescription"],
            waypoints: waypoints,
            firstWaypointLatitude: row["firstWaypointLatitude"],
            firstWaypointLongitude: row["firstWaypointLongitude"],
            isNew: isNewFlag != 0,
            createdDate: Date(timeIntervalSince1970: createdTimestamp),
            lastUpdatedDate: Date(timeIntervalSince1970: updatedTimestamp),
            lastSelectedDate: Date(timeIntervalSince1970: selectedTimestamp),
            reversedRouteId: row["reversedRouteId"]
        )
    }

    private func referenceEntity(from row: Row) -> ReferenceEntity {
        let isNewFlag: Int64 = row["isNew"]
        let isTempFlag: Int64 = row["isTemp"]
        let lastUpdatedTimestamp: Double? = row["lastUpdatedDate"]
        let lastSelectedTimestamp: Double? = row["lastSelectedDate"]

        return ReferenceEntity(
            id: row["id"],
            entityKey: row["entityKey"],
            lastUpdatedDate: lastUpdatedTimestamp.map(Date.init(timeIntervalSince1970:)),
            lastSelectedDate: lastSelectedTimestamp.map(Date.init(timeIntervalSince1970:)),
            isNew: isNewFlag != 0,
            isTemp: isTempFlag != 0,
            coordinate: SSGeoCoordinate(latitude: row["latitude"], longitude: row["longitude"]),
            nickname: row["nickname"],
            estimatedAddress: row["estimatedAddress"],
            annotation: row["annotation"]
        )
    }

    private func persistRoute(_ route: Route, in db: Database) throws {
        try db.execute(
            sql: """
            INSERT INTO routes (
                id, name, routeDescription, firstWaypointLatitude, firstWaypointLongitude,
                isNew, createdDate, lastUpdatedDate, lastSelectedDate, reversedRouteId
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                name = excluded.name,
                routeDescription = excluded.routeDescription,
                firstWaypointLatitude = excluded.firstWaypointLatitude,
                firstWaypointLongitude = excluded.firstWaypointLongitude,
                isNew = excluded.isNew,
                createdDate = excluded.createdDate,
                lastUpdatedDate = excluded.lastUpdatedDate,
                lastSelectedDate = excluded.lastSelectedDate,
                reversedRouteId = excluded.reversedRouteId
            """,
            arguments: [
                route.id,
                route.name,
                route.routeDescription,
                route.firstWaypointLatitude,
                route.firstWaypointLongitude,
                route.isNew ? 1 : 0,
                route.createdDate.timeIntervalSince1970,
                route.lastUpdatedDate.timeIntervalSince1970,
                route.lastSelectedDate.timeIntervalSince1970,
                route.reversedRouteId,
            ]
        )

        try db.execute(sql: "DELETE FROM route_waypoints WHERE routeID = ?", arguments: [route.id])
        for waypoint in route.waypoints.ordered {
            try db.execute(
                sql: """
                INSERT INTO route_waypoints (routeID, waypointIndex, markerId)
                VALUES (?, ?, ?)
                """,
                arguments: [route.id, waypoint.index, waypoint.markerId]
            )
        }
    }

    private func persistReference(_ reference: ReferenceEntity, in db: Database) throws {
        try db.execute(
            sql: """
            INSERT INTO reference_entities (
                id, entityKey, lastUpdatedDate, lastSelectedDate, isNew, isTemp,
                latitude, longitude, nickname, estimatedAddress, annotation
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                entityKey = excluded.entityKey,
                lastUpdatedDate = excluded.lastUpdatedDate,
                lastSelectedDate = excluded.lastSelectedDate,
                isNew = excluded.isNew,
                isTemp = excluded.isTemp,
                latitude = excluded.latitude,
                longitude = excluded.longitude,
                nickname = excluded.nickname,
                estimatedAddress = excluded.estimatedAddress,
                annotation = excluded.annotation
            """,
            arguments: [
                reference.id,
                reference.entityKey,
                reference.lastUpdatedDate?.timeIntervalSince1970,
                reference.lastSelectedDate?.timeIntervalSince1970,
                reference.isNew ? 1 : 0,
                reference.isTemp ? 1 : 0,
                reference.coordinate.latitude,
                reference.coordinate.longitude,
                reference.nickname,
                reference.estimatedAddress,
                reference.annotation,
            ]
        )
    }

    private func setMetadataValue(_ value: String, forKey key: String, in db: Database) throws {
        try db.execute(
            sql: """
            INSERT INTO metadata (key, value)
            VALUES (?, ?)
            ON CONFLICT(key) DO UPDATE SET value = excluded.value
            """,
            arguments: [key, value]
        )
    }
}
