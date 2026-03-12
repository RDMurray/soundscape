//
//  POISearchProviderProtocol.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import SoundscapeIOSData

protocol POISearchProviderProtocol {
    var providerName: String { get }
    
    func search(byKey: String) -> POI?
    
    func objects(predicate: NSPredicate) -> [POI]
}
