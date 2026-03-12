//
//  DataContractRegistry+RealmDefaults.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import SoundscapeIOSRealm

@MainActor
extension DataContractRegistry {
    static func configureWithRealmDefaults() {
        let spatialRead = RealmBackend.makeDefaultSpatialRead()
        installDefaults(
            spatialRead: spatialRead,
            spatialWriteFactory: { spatialRead in
                RealmBackend.makeDefaultSpatialWrite(spatialRead: spatialRead)
            },
            spatialMaintenanceWriteFactory: { spatialRead in
                RealmBackend.makeDefaultSpatialMaintenanceWrite(spatialRead: spatialRead)
            }
        )
    }
}
