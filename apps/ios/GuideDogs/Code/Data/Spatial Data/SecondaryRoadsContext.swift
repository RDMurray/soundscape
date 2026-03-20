//
//  SecondaryRoadsContext.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import CoreLocation
import SSDataDomain
#if canImport(SoundscapeIOSRealm)
import SoundscapeIOSRealm
#endif

extension SecondaryRoadsContext {
    /// A list of localized road names openscape considers secondary, depending on the context.
    var localizedSecondaryRoadNames: [String] {
        secondaryRoadTypes.map { GDLocalizedString("osm.tag.\($0)") }
    }
}

@MainActor
extension Road {
    var intersections: [Intersection] {
        SpatialDataCacheRuntime.intersections(forRoadKey: key)
    }

    func intersection(atCoordinate coordinate: CLLocationCoordinate2D) -> Intersection? {
        intersections.first(where: { $0.coordinate.approximatelyEquals(coordinate) })
    }

    func isMainRoad(context: SecondaryRoadsContext = .standard) -> Bool {
        if !name.isEmpty {
            return true
        }

        let secondaryRoadNames = context.localizedSecondaryRoadNames.map { $0.lowercasedWithAppLocale() }
        return !secondaryRoadNames.contains(localizedName.lowercasedWithAppLocale())
    }
}
