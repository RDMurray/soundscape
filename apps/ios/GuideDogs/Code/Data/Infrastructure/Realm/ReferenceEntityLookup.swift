//
//  ReferenceEntityLookup.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import SSDataDomain

public struct ReferenceEntitySnapshot {
    public let poi: POI
    public let entityKey: String?
    public let isTemporary: Bool
    public let nickname: String?
    public let estimatedAddress: String?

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
    public static func snapshot(byID id: String) -> ReferenceEntitySnapshot? {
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

    public static func setTemporary(id: String, temporary: Bool) throws {
        try RealmReferenceEntity.setTemporary(id: id, temporary: temporary)
    }
}
