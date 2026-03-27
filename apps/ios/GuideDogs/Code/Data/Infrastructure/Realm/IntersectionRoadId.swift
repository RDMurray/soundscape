//
//  IntersectionRoadId.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import struct SoundscapeIOSData.Intersection

/// This class is simply a String wrapper that allows us to have an array of strings
/// stored in Realm with the Intersection object
final class IntersectionRoadId: NSObject {
    @objc dynamic var id: String = ""

    init(withId id: String) {
        self.id = id
    }
}
