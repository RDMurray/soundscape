//
//  SpatialDataRuntimeEntrypoints.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import CoreLocation

@MainActor
enum SpatialSearchBootstrap { }

@MainActor
enum ReverseGeocoderLookup { }

@MainActor
enum SpatialPreviewSamples { }

@MainActor
enum SpatialPreviewEnvironment { }

extension SpatialSearchBootstrap {
    static func configureDefaults() {
        SpatialDataCacheRuntime.configureDefaults()
    }
}

extension ReverseGeocoderLookup {
    static func road(by key: String?) -> Road? {
        SpatialDataCacheRuntime.road(by: key)
    }

    static func poi(by key: String?) -> POI? {
        SpatialDataCacheRuntime.poi(by: key)
    }

    static func intersection(by key: String?) -> Intersection? {
        SpatialDataCacheRuntime.intersection(by: key)
    }

    static func fetchEstimatedAddress(for location: CLLocation, completion: @escaping (GeocodedAddress?) -> Void) {
        SpatialDataCacheRuntime.fetchEstimatedAddress(for: location, completion: completion)
    }
}
