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
    private let road: Road
    public let bearing: CLLocationDirection
    public let direction: Direction
    
    public init(_ road: Road, _ bearing: CLLocationDirection, _ direction: Direction) {
        self.road = road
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
        return lhs.road.key == rhs.road.key && lhs.bearing == rhs.bearing && lhs.direction == rhs.direction
    }
}

@MainActor
extension RoadDirection {
    private var hasExplicitName: Bool {
        !road.name.isEmpty
    }

    var roadName: String {
        road.name
    }

    public var localizedRoadName: String {
        road.localizedName
    }

    public func isSupportedPreviewTraversal(context: SecondaryRoadsContext = .standard) -> Bool {
        guard !context.secondaryRoadTypes.contains(road.type) else {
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
