//
//  SpatialDataDefaults.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation

public enum SpatialDataDefaults {
    public static let zoomLevel: UInt = 16
    public static let cacheDistance: CLLocationDistance = 1000
    public static let initialPOISearchDistance: CLLocationDistance = 200
    public static let expansionPOISearchDistance: CLLocationDistance = 200
    public static let refreshTimeInterval: TimeInterval = 5.0
    public static let refreshDistanceInterval: CLLocationDistance = 5.0
}
