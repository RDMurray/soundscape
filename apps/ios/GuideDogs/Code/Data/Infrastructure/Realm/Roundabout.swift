// Copyright (c) Soundscape Community Contributers.

import Foundation
import MapKit
import SSDataDomain
import SSGeo

@MainActor
public struct Roundabout {
    public struct Summary {
        public let localizedName: String?
        public let isLarge: Bool

        init(localizedName: String?, isLarge: Bool) {
            self.localizedName = localizedName
            self.isLarge = isLarge
        }
    }

    public struct Membership {
        private let intersectionKeys: Set<String>

        init(intersectionKeys: Set<String>) {
            self.intersectionKeys = intersectionKeys
        }

        public func contains(_ intersection: Intersection) -> Bool {
            intersectionKeys.contains(intersection.key)
        }
    }

    private static let minDistanceForLargeRoundabout = CLLocationDistance(90)

    let localizedName: String?
    let intersection: Intersection
    private let exits: [Intersection: [Road]]

    var isLarge: Bool {
        Self.maxDistance(from: intersection, to: Array(exits.keys)) > Self.minDistanceForLargeRoundabout
    }

    public var summary: Summary {
        Summary(localizedName: localizedName, isLarge: isLarge)
    }

    public var membership: Membership {
        Membership(intersectionKeys: Set(exits.keys.map(\.key)))
    }

    var location: CLLocation {
        intersection.location
    }

    init?(intersection: Intersection) {
        guard intersection.isPartOfRoundabout else {
            return nil
        }

        guard let exits = Self.exits(for: intersection) else {
            return nil
        }

        self.intersection = intersection
        self.exits = exits
        localizedName = Self.roundaboutLocalizedName(for: intersection)
    }
}

extension Roundabout {
    private static var invalidRoundaboutNames: [String] {
        [
            "osm.tag.road",
            "osm.tag.highway",
            "osm.tag.roundabout",
            "osm.tag.residential_street",
            "osm.tag.walking_path",
            "osm.tag.bicycle_path",
            "osm.tag.service_road",
        ].map { RealmBackendSupportRuntime.localizedString($0) }
    }

    static func roundaboutLocalizedName(for intersection: Intersection) -> String? {
        guard let localizedName = intersection.roundaboutRoads.first?.localizedName else {
            return nil
        }

        let lowercasedName = RealmBackendSupportRuntime.lowercasedWithCurrentLocale(localizedName)
        let lowercasedInvalidNames = invalidRoundaboutNames.map(RealmBackendSupportRuntime.lowercasedWithCurrentLocale)

        guard !lowercasedInvalidNames.contains(lowercasedName) else {
            return nil
        }

        return localizedName
    }
}

extension Roundabout {
    public func exitDirections(relativeTo heading: CLLocationDirection) -> [RoadDirection]? {
        var roundaboutExitDirections: [RoadDirection] = []

        for (intersection, roads) in exits {
            for road in roads {
                guard let directions = intersection.directions(for: road, relativeTo: heading) else {
                    continue
                }

                for direction in directions {
                    guard roundaboutExitDirections.firstIndex(where: {
                        $0.direction == direction.direction && $0.road.name == direction.road.name
                    }) == nil else {
                        RealmBackendSupportRuntime.logIntersectionWarning(
                            "An exit direction has been detected twice, excluding: <\(direction.road.name), \(direction.direction)>."
                        )
                        continue
                    }

                    roundaboutExitDirections.append(direction)
                }
            }
        }

        return roundaboutExitDirections.sorted(by: RoadDirection.clockwiseSort)
    }
}

extension Roundabout {
    fileprivate static func exits(for intersection: Intersection) -> [Intersection: [Road]]? {
        guard intersection.isPartOfRoundabout else {
            return nil
        }

        var visited = Set<Intersection>()
        return exits(intersection: intersection, visited: &visited)
    }

    private static func exits(intersection: Intersection,
                              visited: inout Set<Intersection>) -> [Intersection: [Road]] {
        visited.insert(intersection)

        var allExits: [Intersection: [Road]] = [:]
        var currentExits: [Road] = []

        let lowercasedSecondaryRoadNames = SecondaryRoadsContext.standard.localizedSecondaryRoadNames.map(
            RealmBackendSupportRuntime.lowercasedWithCurrentLocale
        )

        for road in intersection.roads {
            guard !lowercasedSecondaryRoadNames.contains(
                RealmBackendSupportRuntime.lowercasedWithCurrentLocale(road.localizedName)
            ) else {
                continue
            }

            guard road.roundabout else {
                currentExits.append(road)
                continue
            }

            let region = MKCoordinateRegion(
                center: intersection.coordinate,
                latitudinalMeters: 500,
                longitudinalMeters: 500
            )
            let roadIntersections = road.intersections.filter { region.contains($0.coordinate) }
            guard !roadIntersections.isEmpty else {
                continue
            }

            for roadIntersection in roadIntersections {
                guard !roadIntersection.isEqual(intersection) else {
                    continue
                }

                guard !visited.contains(roadIntersection) else {
                    continue
                }

                let result = exits(intersection: roadIntersection, visited: &visited)
                guard !result.isEmpty else {
                    continue
                }

                allExits.merge(result, uniquingKeysWith: +)
            }
        }

        if !currentExits.isEmpty {
            allExits[intersection] = currentExits
        }

        return allExits
    }
}

extension Roundabout {
    fileprivate static func maxDistance(from intersection: Intersection,
                                        to intersections: [Intersection]) -> CLLocationDistance {
        guard !intersections.isEmpty else {
            return 0.0
        }

        let intersectionLocation = intersection.location
        var maxDistance = CLLocationDistance(0.0)

        for currentIntersection in intersections {
            let distance = SSGeoMath.distanceMeters(
                from: currentIntersection.coordinate.ssGeoCoordinate,
                to: intersectionLocation.coordinate.ssGeoCoordinate
            )
            if distance > maxDistance {
                maxDistance = distance
            }
        }

        return maxDistance
    }
}

private extension MKCoordinateRegion {
    func contains(_ coordinate: CLLocationCoordinate2D) -> Bool {
        let topLeft = northWest
        let bottomRight = southEast

        return coordinate.latitude < topLeft.latitude
            && coordinate.latitude > bottomRight.latitude
            && coordinate.longitude > topLeft.longitude
            && coordinate.longitude < bottomRight.longitude
    }
}
