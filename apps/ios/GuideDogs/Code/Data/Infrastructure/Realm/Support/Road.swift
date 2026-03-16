//
//  Road.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation
import SSDataDomain
import SSGeo
import SoundscapeIOSData

public protocol Road: POI {
    @MainActor var intersections: [Intersection] { get }
}

@MainActor
public extension Road {
    var intersections: [Intersection] {
        SpatialDataCache.intersections(forRoadKey: key) ?? []
    }
}

// MARK: - Main Road Detection Type

private enum MainRoadDetectionType {
    /// Detect a main road by its name
    case roadName
    
    /// Detect a main road by its type
    case roadType
}

// MARK: - Road Direction at Intersection

private enum RoadDirectionAtIntersection {
    /// The road is leading up to an intersection
    ///        →
    /// --------------⦿
    case leading
    
    /// The road continues on from an intersection
    ///        →
    /// ⦿--------------
    case trailing
    
    /// The road is leading up to and continues on from an intersection
    ///    →       →
    /// -------⦿-------
    case leadingAndTrailing
    
    /// The road does not contain the intersection
    case none
}

// MARK: - Bearing

@MainActor
extension Road {
    var roundabout: Bool {
        get {
            (self as? GDASpatialDataResultEntity)?.roundabout ?? false
        }
        set {
            (self as? GDASpatialDataResultEntity)?.roundabout = newValue
        }
    }

    /// Calculates the road bearing.
    ///
    /// Illustration:
    /// ```
    /// //          / B  /  - Reference road coordinate
    /// //         / ↗︎  /   - Bearing from A to B
    /// // -------     /
    /// // A          /     - First road coordinate
    /// // ----------
    /// ```
    ///
    /// - Parameters:
    ///   - maxRoadDistance: The max distance for the reference coordinate.
    ///   - reversedDirection: If set to `true`, the bearing will be calculated for the reverse road path.
    /// - Returns: The bearing from the first coordinate on the road path to another reference
    /// coordinate along the path, cauclualted with the `maxRoadDistance` value.
    func bearing(maxRoadDistance: CLLocationDistance = SSGeoPath.maxDistanceForBearingCalculation,
                 reversedDirection: Bool = false) -> CLLocationDirection? {
        guard let coordinates = self.coordinates, !coordinates.isEmpty else { return nil }

        return SSGeoPath.pathBearing(
            for: (reversedDirection ? coordinates.reversed() : coordinates).map(\.ssGeoCoordinate),
            maxDistance: maxRoadDistance
        )
    }
    
}

// MARK: - Road Helper

@MainActor
extension Road {
    
    /// Road type (via openscape custom tag), such as "walking_path", "service_road", "road", etc.
    var type: String {
        guard let osmObject = self as? GDASpatialDataResultEntity else { return "road" }
        return osmObject.nameTag
    }
    
    public var coordinates: [CLLocationCoordinate2D]? {
        guard let osmEntity = self as? GDASpatialDataResultEntity else { return nil }
        guard let points = osmEntity.coordinates as? GALine else { return nil }
        return points.map { CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) }
    }

    public func matchesType(of other: Road) -> Bool {
        type == other.type
    }

    public func differsInType(from other: Road) -> Bool {
        type != other.type
    }

    public func matchesAnyType(in types: [String]) -> Bool {
        types.contains(type)
    }
    
    public func isMainRoad(context: SecondaryRoadsContext = .standard) -> Bool {
        isMainRoad(context: context, detectionType: .roadName)
    }

    func supportsPreviewTraversal() -> Bool {
        isMainRoad(context: .standard, detectionType: .roadType)
    }

    func isMainRoadByType(context: SecondaryRoadsContext = .standard) -> Bool {
        isMainRoad(context: context, detectionType: .roadType)
    }

    private func isMainRoad(context: SecondaryRoadsContext, detectionType: MainRoadDetectionType) -> Bool {
        switch detectionType {
        case .roadName:
            // If the road has a given name, it is a main road.
            if !name.isEmpty {
                return true
            }
            
            // Make sure the road's synthesized name is not included in the secondary roads list
            let secondaryRoadNames = context.localizedSecondaryRoadNames.map(RealmBackendSupportRuntime.lowercasedWithCurrentLocale)
            return !secondaryRoadNames.contains(RealmBackendSupportRuntime.lowercasedWithCurrentLocale(localizedName))
        case .roadType:
            return !context.secondaryRoadTypes.contains(self.type)
        }
    }
    
    /// Returns the road direction type at an intersection
    private func direction(at intersection: Intersection) -> RoadDirectionAtIntersection {
        guard let roadCoordinates = coordinates else { return .none }
        let intersectionCoordinate = intersection.coordinate
        
        if let firstCoordinate = roadCoordinates.first,
           intersectionCoordinate.approximatelyEquals(firstCoordinate) {
            return .leading
        } else if let lastCoordinate = roadCoordinates.last,
                  intersectionCoordinate.approximatelyEquals(lastCoordinate) {
            return .trailing
        } else if roadCoordinates.contains(where: { $0.approximatelyEquals(intersectionCoordinate) }) {
            return .leadingAndTrailing
        }
        
        return .none
    }
    
}
