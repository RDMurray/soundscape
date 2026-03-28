//
//  GRDBUserDataStore+Realm.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import SSGRDB
import SSDataDomain

public typealias GRDBUserDataStore = SSGRDB.GRDBUserDataStore

public enum RealmGRDBUserDataStore {
    private static let importMetadataKey = "realm_user_data_imported"

    public static func defaultDatabaseURL() -> URL {
        guard let databaseURL = RealmHelper.databaseConfig.fileURL else {
            return GRDBUserDataStore.fallbackDatabaseURL()
        }

        return databaseURL.deletingPathExtension().appendingPathExtension("sqlite")
    }

    @MainActor
    public static func openDefaultStore() throws -> GRDBUserDataStore {
        try GRDBUserDataStore(
            databaseURL: defaultDatabaseURL(),
            importMetadataKey: importMetadataKey,
            userDataLoader: loadRealmUserData
        )
    }

    @MainActor
    @discardableResult
    public static func importRealmUserDataIfNeeded(into store: GRDBUserDataStore) throws -> Bool {
        try store.importUserDataIfNeeded()
    }

    @MainActor
    private static func loadRealmUserData() throws -> GRDBUserDataStore.ImportedUserData {
        let database = try RealmHelper.getDatabaseRealm()
        return (
            references: database.objects(RealmReferenceEntity.self).map { $0.domainEntity },
            routes: database.objects(RealmRoute.self).map { $0.domainModel }
        )
    }
}
