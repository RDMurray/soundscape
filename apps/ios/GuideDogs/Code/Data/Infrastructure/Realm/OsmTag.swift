//
//  OsmTag.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Licensed under the MIT License.
//

import Foundation

final class OsmTag: NSObject {
    
    @objc dynamic var key = ""
    
    @objc dynamic var name = ""
    
    @objc dynamic var value = ""
    
    init(name: String, value: String) {
        self.name = name
        self.value = value
        self.key = name + "=" + value
    }
}
