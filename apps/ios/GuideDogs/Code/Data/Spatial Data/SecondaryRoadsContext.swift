//
//  SecondaryRoadsContext.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import SSDataDomain
#if canImport(SoundscapeIOSRealm)
import SoundscapeIOSRealm
#endif

private enum AppMainRoadDetectionType {
    case roadName
    case roadType
}

@MainActor
extension Road {
    func isMainRoad(context: SecondaryRoadsContext = .standard) -> Bool {
        isMainRoad(context: context, detectionType: .roadName)
    }

    func supportsPreviewTraversal() -> Bool {
        isMainRoad(context: .standard, detectionType: .roadType)
    }

    private func isMainRoad(context: SecondaryRoadsContext, detectionType: AppMainRoadDetectionType) -> Bool {
        switch detectionType {
        case .roadName:
            if !name.isEmpty {
                return true
            }

            let secondaryRoadNames = context.localizedSecondaryRoadNames.map { $0.lowercasedWithAppLocale() }
            return !secondaryRoadNames.contains(localizedName.lowercasedWithAppLocale())
        case .roadType:
            return !matchesAnyType(in: context.secondaryRoadTypes)
        }
    }
}

@MainActor
extension RoadDirection {
    func isMainRoad(context: SecondaryRoadsContext = .standard) -> Bool {
        if !roadName.isEmpty {
            return true
        }

        let secondaryRoadNames = context.localizedSecondaryRoadNames.map { $0.lowercasedWithAppLocale() }
        return !secondaryRoadNames.contains(localizedRoadName.lowercasedWithAppLocale())
    }

    func supportsPreviewTraversal() -> Bool {
        !matchesAnyRoadType(in: SecondaryRoadsContext.standard.secondaryRoadTypes)
    }
}

extension SecondaryRoadsContext {
    /// A list of localized road names openscape considers secondary, depending on the context.
    var localizedSecondaryRoadNames: [String] {
        secondaryRoadTypes.map { GDLocalizedString("osm.tag.\($0)") }
    }
}
