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
    private var roadType: String {
        SpatialDataCacheRuntime.roadType(forKey: key) ?? "road"
    }

    var intersections: [Intersection] {
        SpatialDataCacheRuntime.intersections(forRoadKey: key)
    }

    var coordinates: [CLLocationCoordinate2D]? {
        SpatialDataCacheRuntime.roadCoordinates(forKey: key)
    }

    func intersection(atCoordinate coordinate: CLLocationCoordinate2D) -> Intersection? {
        intersections.first(where: { $0.coordinate.approximatelyEquals(coordinate) })
    }

    func differsInType(from other: Road) -> Bool {
        roadType != other.roadType
    }

    func isMainRoad(context: SecondaryRoadsContext = .standard) -> Bool {
        if !name.isEmpty {
            return true
        }

        let secondaryRoadNames = context.localizedSecondaryRoadNames.map { $0.lowercasedWithAppLocale() }
        return !secondaryRoadNames.contains(localizedName.lowercasedWithAppLocale())
    }
}

@MainActor
extension Intersection {
    func localizedName(excluding excludedRoadName: String? = nil) -> String {
        var localizedRoadNames = roads
            .map(\.localizedName)
            .filter { !$0.isEmpty }
            .dropDuplicates()

        if let excludedRoadName {
            let excluded = localizedRoadNames.filter { $0 != excludedRoadName }
            if !excluded.isEmpty {
                localizedRoadNames = excluded
            }
        }

        guard !localizedRoadNames.isEmpty else {
            return GDLocalizedString("osm.tag.intersection")
        }

        let formatter = ListFormatter()
        formatter.locale = LocalizationContext.currentAppLocale

        return formatter.string(from: localizedRoadNames) ?? GDLocalizedString("osm.tag.intersection")
    }
}
