//
//  RoadDirection.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation
import SSDataDomain
import SSLanguage

public struct RoadDirection {
    private let roadKey: String
    private let roadType: String
    let roadName: String
    public let localizedRoadName: String
    public let bearing: CLLocationDirection
    public let direction: Direction
    
    @MainActor
    public init(_ road: Road, _ bearing: CLLocationDirection, _ direction: Direction) {
        roadKey = road.key
        roadType = road.type
        roadName = road.name
        localizedRoadName = road.localizedName
        self.bearing = bearing
        self.direction = direction
    }
}

// MARK: - Sort Helpers

extension Direction {
    /// A clockwise sort order starting with `.behind`
    fileprivate var clockwiseSortOrder: Int {
        switch self {
        case .behind:      return 0
        case .behindLeft:  return 1
        case .left:        return 2
        case .aheadLeft:   return 3
        case .ahead:       return 4
        case .aheadRight:  return 5
        case .right:       return 6
        case .behindRight: return 7
        case .unknown:     return 8
        }
    }
}

extension RoadDirection: Equatable {
    public static func == (lhs: RoadDirection, rhs: RoadDirection) -> Bool {
        lhs.roadKey == rhs.roadKey && lhs.bearing == rhs.bearing && lhs.direction == rhs.direction
    }
}

@MainActor
extension RoadDirection {
    private var hasExplicitName: Bool {
        !roadName.isEmpty
    }

    public func isSupportedPreviewTraversal(context: SecondaryRoadsContext = .standard) -> Bool {
        guard !context.secondaryRoadTypes.contains(roadType) else {
            return false
        }

        if hasExplicitName {
            return true
        }

        let secondaryRoadNames = context.localizedSecondaryRoadNames.map(
            RealmBackendSupportRuntime.lowercasedWithCurrentLocale
        )
        return !secondaryRoadNames.contains(
            RealmBackendSupportRuntime.lowercasedWithCurrentLocale(localizedRoadName)
        )
    }

    static func clockwiseSort(_ lhs: RoadDirection, _ rhs: RoadDirection) -> Bool {
        lhs.direction.clockwiseSortOrder < rhs.direction.clockwiseSortOrder
    }
}
