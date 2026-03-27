//
//  AppDelegate+Extensions.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import RealmSwift

@MainActor
enum RealmMigrationRuntime {
    struct Integration {
        var trackMigrationFailure: (String) -> Void

        static let unconfigured = Self(trackMigrationFailure: { _ in
            RealmMigrationRuntime.debugAssertUnconfigured(#function)
        })
    }

    private static var integration = Integration.unconfigured

    static func configure(with integration: Integration) {
        self.integration = integration
    }

    static func resetForTesting() {
        integration = .unconfigured
    }

    static func trackMigrationFailure(forRealmNamed realmName: String) {
        integration.trackMigrationFailure(realmName)
    }

    nonisolated private static func debugAssertUnconfigured(_ method: StaticString) {
#if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            assertionFailure("RealmMigrationRuntime is unconfigured when calling \(method)")
        }
#endif
    }
}

/// A class of static methods used for making the Realm migration code more modular
class RealmMigrationTools {
    class func migrateIfNeeded() {
        migrate(database: RealmHelper.databaseConfig)
    }

    /// Migrates the Realm user-data database used by Soundscape to the most recent schema version. Upon
    /// changing any Realm objects in Soundscape, a migration must be written and the schema version
    /// must be incremented. If there is no actual migration code is needed, you must still increment to
    /// the schema version to acknowledge the change.
    ///
    /// - Parameter db: Configuration of the user-data Realm database.
    class func migrate(database db: Realm.Configuration) {
        var databaseConfig = db

        databaseConfig.migrationBlock = {(migration, oldSchemaVersion) in
            // To add a new migration:
            //   1. Go to RealmHelper.swift and increment the schema version of the correct configuration
            //      object.
            //   2. Add your migration code to this migration block (see template below). Migrations
            //      should be wrapped in `if oldSchemaVersion < [your new schema version] { ... } `
            //
            // TEMPLATE:
            //
            // if oldSchemaVersion < n {
            //
            //    // MIGRATION NOTES: [Write your migration notes here...]
            //
            // }
        }

        _ = RealmMigrationTools.runSafeMigration(config: databaseConfig)
    }
    
    /// Runs a Realm migration by loading the Realm specified by the provided configuration
    /// object. If the schema has not changed, no migration will be run. If the schema has
    /// changed, a migration will be run synchronously. If there are any errors when trying
    /// to load the Realm, the configuration will be altered to completely delete the Realm
    /// and start fresh (nuclear option simply intended to prevent crashes).
    ///
    /// - Parameters:
    ///   - config: Realm configuration object for the Realm that needs to be initialized
    private class func runSafeMigration(config configToMigrate: Realm.Configuration) -> Bool {
        let config = configToMigrate
        let realmName = config.fileURL?.lastPathComponent ?? "unknown file"
        
        do {
            // Assuming the configuration object specifies how to handle migrations,
            // opening the Realm will perform the migration synchronously
            _ = try Realm(configuration: config)
            
            RealmBackendSupportRuntime.logAppInfo("Realm file migrated if need be (\(realmName))")
            
            return true
        } catch {
            // Log a telemetry event saying that a crash was averted in migrating the specified Realm,
            // but to do so, we had to remove the Realm and start fresh... This means that users may have
            // lost data.

            Task { @MainActor in
                RealmMigrationRuntime.trackMigrationFailure(forRealmNamed: realmName)
            }
            return false
        }
    }
    
}
