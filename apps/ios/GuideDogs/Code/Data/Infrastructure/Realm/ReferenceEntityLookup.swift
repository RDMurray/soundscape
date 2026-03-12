//
//  ReferenceEntityLookup.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import SSDataDomain

struct ReferenceEntitySnapshot {
    let poi: POI
    let entityKey: String?
    let isTemporary: Bool
    let nickname: String?
    let estimatedAddress: String?

    init(
        poi: POI,
        entityKey: String?,
        isTemporary: Bool,
        nickname: String?,
        estimatedAddress: String?
    ) {
        self.poi = poi
        self.entityKey = entityKey
        self.isTemporary = isTemporary
        self.nickname = nickname
        self.estimatedAddress = estimatedAddress
    }
}

@MainActor
public enum ReferenceEntityLookup {
    public static func poi(byID id: String) -> POI? {
        snapshot(byID: id)?.poi
    }

    public static func entityKey(byID id: String) -> String? {
        snapshot(byID: id)?.entityKey
    }

    public static func isTemporary(byID id: String) -> Bool {
        snapshot(byID: id)?.isTemporary ?? false
    }

    public static func nickname(byID id: String) -> String? {
        snapshot(byID: id)?.nickname
    }

    public static func estimatedAddress(byID id: String) -> String? {
        snapshot(byID: id)?.estimatedAddress
    }

    static func snapshot(byID id: String) -> ReferenceEntitySnapshot? {
        guard let entity = RealmReferenceEntity.entity(byID: id) else {
            return nil
        }

        return ReferenceEntitySnapshot(
            poi: entity.getPOI(),
            entityKey: entity.entityKey,
            isTemporary: entity.isTemp,
            nickname: entity.nickname,
            estimatedAddress: entity.estimatedAddress
        )
    }
}
