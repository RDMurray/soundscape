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
        let defaults = RealmBackend.makeDefaultContracts()
        installDefaults(
            spatialRead: defaults.spatialRead,
            spatialWriteFactory: { spatialRead in
                RealmSpatialWriteContract(spatialRead: spatialRead)
            },
            spatialMaintenanceWriteFactory: { spatialRead in
                RealmSpatialMaintenanceWriteContract(spatialRead: spatialRead)
            }
        )
    }
}
