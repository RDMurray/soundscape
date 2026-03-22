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
import SSGeo
import SSLanguage
import SoundscapeIOSData
#if canImport(SoundscapeIOSRealm)
import SoundscapeIOSRealm
#endif

extension SecondaryRoadsContext {
    /// A list of localized road names openscape considers secondary, depending on the context.
    var localizedSecondaryRoadNames: [String] {
        secondaryRoadTypes.map { GDLocalizedString("osm.tag.\($0)") }
    }
}

struct RoadDirection {
    private let roadKey: String
    private let roadType: String
    let roadName: String
    let localizedRoadName: String
    let bearing: CLLocationDirection
    let direction: Direction

    @MainActor
    init(_ road: Road, _ bearing: CLLocationDirection, _ direction: Direction) {
        roadKey = road.key
        roadType = SpatialDataCacheRuntime.roadType(forKey: road.key) ?? "road"
        roadName = road.name
        localizedRoadName = road.localizedName
        self.bearing = bearing
        self.direction = direction
    }
}

extension RoadDirection: Equatable {
    static func == (lhs: RoadDirection, rhs: RoadDirection) -> Bool {
        lhs.roadKey == rhs.roadKey && lhs.bearing == rhs.bearing && lhs.direction == rhs.direction
    }
}

extension RoadDirection {
    @MainActor
    func isSupportedPreviewTraversal(context: SecondaryRoadsContext = .standard) -> Bool {
        guard !context.secondaryRoadTypes.contains(roadType) else {
            return false
        }

        if !roadName.isEmpty {
            return true
        }

        let secondaryRoadNames = context.localizedSecondaryRoadNames.map { $0.lowercasedWithAppLocale() }
        return !secondaryRoadNames.contains(localizedRoadName.lowercasedWithAppLocale())
    }
}

@MainActor
extension Road {
    var roundabout: Bool {
        SpatialDataCacheRuntime.roadIsRoundabout(forKey: key)
    }

    func bearing(maxRoadDistance: CLLocationDistance = SSGeoPath.maxDistanceForBearingCalculation,
                 reversedDirection: Bool = false) -> CLLocationDirection? {
        guard let coordinates, !coordinates.isEmpty else {
            return nil
        }

        let path = reversedDirection ? Array(coordinates.reversed()) : coordinates
        return SSGeoPath.pathBearing(for: path.map(\.ssGeoCoordinate), maxDistance: maxRoadDistance)
    }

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
    var roads: [Road] {
        SpatialDataCacheRuntime.roads(forIntersectionKey: key)
    }

    public var location: CLLocation {
        CLLocation(coordinate)
    }

    public var localizedName: String {
        localizedName(excluding: nil)
    }

    func directions(relativeTo heading: CLLocationDirection) -> [RoadDirection]? {
        let roads = self.roads
        guard !roads.isEmpty else {
            return nil
        }

        var computedDirections: [RoadDirection] = []
        var seenDirectionKeys = Set<String>()

        for road in roads {
            guard let roadDirections = directions(for: road, relativeTo: heading), !roadDirections.isEmpty else {
                GDLogIntersectionWarn("A road direction could not be computed for road with ID: \(road.key)")
                continue
            }

            for direction in roadDirections {
                let directionKey = "\(road.name)|\(direction.direction)"
                guard !seenDirectionKeys.contains(directionKey) else {
                    GDLogIntersectionWarn(
                        "A road direction has been detected twice, excluding: (\(road.name), \(direction.direction))."
                    )
                    continue
                }

                seenDirectionKeys.insert(directionKey)
                computedDirections.append(direction)
            }
        }

        return computedDirections.sorted { lhs, rhs in
            clockwiseSortOrder(for: lhs.direction) < clockwiseSortOrder(for: rhs.direction)
        }
    }

    func directions(for road: Road, relativeTo heading: CLLocationDirection) -> [RoadDirection]? {
        guard let roadCoordinates = road.coordinates, roadCoordinates.count > 1 else {
            GDLogIntersectionInfo("Road coordinates not valid for road: \(road.name)")
            return nil
        }

        let intersectionCoordinate = coordinate

        if intersectionCoordinate.approximatelyEquals(roadCoordinates.first!) {
            guard let bearing = road.bearing() else {
                return nil
            }

            return [RoadDirection(road, bearing, Direction(from: heading, to: bearing, type: .leftRight))]
        } else if intersectionCoordinate.approximatelyEquals(roadCoordinates.last!) {
            guard let bearing = road.bearing(reversedDirection: true) else {
                return nil
            }

            return [RoadDirection(road, bearing, Direction(from: heading, to: bearing, type: .leftRight))]
        } else {
            guard let intersectionCoordinateIndex = roadCoordinates.firstIndex(where: {
                $0.approximatelyEquals(intersectionCoordinate)
            }) else {
                GDLogIntersectionInfo("Could not find an intersection coordinate for road: \(road.name)")
                return nil
            }

            let path1 = Array(roadCoordinates[intersectionCoordinateIndex...])
            let path2 = Array(roadCoordinates[...intersectionCoordinateIndex].reversed())

            var directions: [RoadDirection] = []

            if let path1Bearing = pathBearing(for: path1) {
                directions.append(RoadDirection(road,
                                                path1Bearing,
                                                Direction(from: heading, to: path1Bearing, type: .leftRight)))
            }

            if let path2Bearing = pathBearing(for: path2) {
                directions.append(RoadDirection(road,
                                                path2Bearing,
                                                Direction(from: heading, to: path2Bearing, type: .leftRight)))
            }

            return directions
        }
    }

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
    private func pathBearing<S: Sequence>(for coordinates: S) -> CLLocationDirection? where S.Element == CLLocationCoordinate2D {
        SSGeoPath.pathBearing(for: Array(coordinates).map(\.ssGeoCoordinate),
                              maxDistance: SSGeoPath.maxDistanceForBearingCalculation)
    }

    private func clockwiseSortOrder(for direction: Direction) -> Int {
        switch direction {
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
