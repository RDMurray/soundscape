//
//  RealmString.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Licensed under the MIT License.
//

import Foundation

final class RealmString: NSObject {
    @objc dynamic var string: String = ""

    init(string: String) {
        self.string = string
    }
}
