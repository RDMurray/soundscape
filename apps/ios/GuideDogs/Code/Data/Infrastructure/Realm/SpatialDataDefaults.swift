//
//  SpatialDataDefaults.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation

enum SpatialDataDefaults {
    static let zoomLevel: UInt = 16
    static let cacheDistance: CLLocationDistance = 1000
    static let initialPOISearchDistance: CLLocationDistance = 200
    static let expansionPOISearchDistance: CLLocationDistance = 200
    static let refreshTimeInterval: TimeInterval = 5.0
    static let refreshDistanceInterval: CLLocationDistance = 5.0
}
