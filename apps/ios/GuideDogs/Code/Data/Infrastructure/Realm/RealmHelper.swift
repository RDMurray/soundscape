//
//  RealmHelper.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import RealmSwift

final class RealmHelper {
    fileprivate static let shared = RealmHelper()
    let databaseConfig: Realm.Configuration

    private init() {
        var databaseConfig = Realm.Configuration.defaultConfiguration

        databaseConfig.fileURL = databaseConfig.fileURL?.deletingLastPathComponent().appendingPathComponent("database").appendingPathExtension("realm")
        databaseConfig.schemaVersion = 1

        // migration block to version 1
        databaseConfig.migrationBlock = { migration, oldSchemaVersion in
            if oldSchemaVersion < 1 {
                // No manual migration needed because `reversedRouteId` is optional
            }
        }

        databaseConfig.objectTypes = [RealmReferenceEntity.self, RealmRoute.self, RealmRouteWaypoint.self]

        self.databaseConfig = databaseConfig
    }
}

extension RealmHelper {
    static var databaseConfig: Realm.Configuration {
        return RealmHelper.shared.databaseConfig
    }
    
    class func getDatabaseRealm() throws -> Realm {
        return try Realm(configuration: databaseConfig)
    }
    
    class func getDatabaseRealm(config: Realm.Configuration = databaseConfig) throws -> Realm {
        return try Realm(configuration: config)
    }
}
