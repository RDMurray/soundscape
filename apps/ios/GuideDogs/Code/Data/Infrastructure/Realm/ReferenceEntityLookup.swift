//
//  ReferenceEntityLookup.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import SSDataContracts
import SSDataDomain

@MainActor
enum ReferenceEntityLookup {
    static func poi(byID id: String) -> POI? {
        RealmReferenceEntity.entity(byID: id)?.getPOI()
    }

    static func entityKey(byID id: String) -> String? {
        RealmReferenceEntity.entity(byID: id)?.entityKey
    }

    static func isTemporary(byID id: String) -> Bool {
        RealmReferenceEntity.entity(byID: id)?.isTemp ?? false
    }

    static func nickname(byID id: String) -> String? {
        RealmReferenceEntity.entity(byID: id)?.nickname
    }

    static func estimatedAddress(byID id: String) -> String? {
        RealmReferenceEntity.entity(byID: id)?.estimatedAddress
    }

    static func cachedAddressRecord(byID id: String) -> SSDataContracts.AddressCacheRecord? {
        (RealmReferenceEntity.entity(byID: id)?.getPOI() as? Address)?.addressCacheRecord
    }
}
