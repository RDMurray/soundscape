//
//  DataContractRegistry+RealmDefaults.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation

@MainActor
extension DataContractRegistry {
    static func configureWithRealmDefaults() {
        RealmBackend.installDefaults()
    }
}
