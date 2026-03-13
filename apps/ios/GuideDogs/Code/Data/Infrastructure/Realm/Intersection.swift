//
//  Intersection.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation
import RealmSwift
import SSDataDomain
import SSGeo
import SSLanguage
import SoundscapeIOSData

@MainActor
enum IntersectionRuntime {
    @MainActor
    struct Integration {
        var didPreventMultipleIntersectionRepresentation: (Int) -> Void

        static let unconfigured = Self(
            didPreventMultipleIntersectionRepresentation: { _ in
                IntersectionRuntime.debugAssertUnconfigured(#function)
            }
        )
    }

    private static var integration = Integration.unconfigured

    static func configure(with integration: Integration) {
        self.integration = integration
    }

    static func resetForTesting() {
        integration = .unconfigured
    }

    static func didPreventMultipleIntersectionRepresentation(count: Int) {
        integration.didPreventMultipleIntersectionRepresentation(count)
    }

    nonisolated private static func debugAssertUnconfigured(_ method: StaticString) {
#if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            assertionFailure("IntersectionRuntime is unconfigured when calling \(method)")
        }
#endif
    }
}

//--------------------//
// Intersection Types //
//--------------------//

//  Road Switch
//
//  | ↑ |
//  | B |
//  |   |
//  | ↑ |
//  | * |
//  |   |
//  | A |
//  | ↓ |

//  Turn Right
//   _____________
//  |          B →
//  | ↑  _________
//  | * |
//  |   |
//  | A |
//  | ↓ |

//  Turn Left
//  _____________
//  ← B          |
//  _________  ↑ |
//           | * |
//           |   |
//           | A |
//           | ↓ |

//  Side Road Right
//
//  | ↑ |
//  | A |
//  |   |_________
//  |          B →
//  | ↑  _________
//  | * |
//  |   |
//  | A |
//  | ↓ |
//
// Example: (51.457252, -0.970259) Side Road intersection with roads:
// Blagrave Street and Valpy Street.

//  Side Road Left
//
//           | ↑ |
//           | A |
//  _________|   |
//  ← B          |
//  _________  ↑ |
//           | * |
//           |   |
//           | A |
//           | ↓ |

//  T1
//  ___________________
//  ← B             B →
//  _______     _______
//         | ↑ |
//         | * |
//         |   |
//         | A |
//         | ↓ |
//
// Example: (51.455014, -0.982331) T intersection with roads:
// Russell Street and Oxford Street.
//
// Example: (51.455674, -0.973149) [Issue] T intersection with only (right) road.
// Broad Street and Chain Street.

//  T2
//  ___________________
//  ← B             C →
//  _______     _______
//         | ↑ |
//         | * |
//         |   |
//         | A |
//         | ↓ |

//  Cross1
//         | ↑ |
//         | A |
//  _______|   |_______
//  ← B             B →
//  _______     _______
//         | ↑ |
//         | * |
//         |   |
//         | A |
//         | ↓ |

//  Cross2
//         | ↑ |
//         | A |
//  _______|   |_______
//  ← B             C →
//  _______     _______
//         | ↑ |
//         | * |
//         |   |
//         | A |
//         | ↓ |

//  Multi
//         | ↑ |
//         | D |
//  _______|   |_______
//  ← B             C →
//  _______     _______
//         | ↑ |
//         | * |
//         |   |
//         | A |
//         | ↓ |
//
// Example: (51.455464, -0.975333) Multi (cross) intersection with roads:
// Oxford Road, West Street, Broad Street and St Mary's Butts.

public class Intersection: Object, Locatable, Localizable {
    
    // MARK: Types
    
    // MARK: Realm properties
    
    /// Synthesized primary key for this intersection
    @objc public dynamic var key: String = ""
    
    /// Array of the road POIs that meet at this intersection
    let roadIds = List<IntersectionRoadId>()
    
    /// Latitude of the intersection
    @objc public dynamic var latitude: CLLocationDegrees = 0.0
    
    /// Longitude of the intersection
    @objc public dynamic var longitude: CLLocationDegrees = 0.0
    
    // MARK: Non-Realm Properties
    
    /// The set of roads that participate in this intersection
    @MainActor
    public var roads: [Road] {
        roadKeys.compactMap { SpatialDataCache.road(withKey: $0) }
    }
    
    // Some intersections can contain the same road more than once, for example if one road loops back to the intersection.
    // Example: https://www.openstreetmap.org/way/189315310
    @MainActor
    public var distinctRoads: [Road] {
        return roadKeys
            .dropDuplicates()
            .compactMap { SpatialDataCache.road(withKey: $0) }
    }

    public var roadKeys: [String] {
        roadIds.map(\.id)
    }
    
    @MainActor
    var localizedRoadNames: [String] {
        return self.roads
            .map { $0.localizedName }
            .filter { !$0.isEmpty }
            .dropDuplicates()
    }
    
    /// Name of the intersection
    private var _localizedName = ""
    @MainActor
    public var localizedName: String {
        if _localizedName.isEmpty {
            _localizedName = localizedName()
        }
        
        return _localizedName
    }
    
    /// Calculated property which synthesizes a `CLLocation` object for the location of the intersection
    public var location: CLLocation {
        return CLLocation(latitude: self.latitude, longitude: self.longitude)
    }
    
    /// Calculated property which synthesizes a `CLLocationCoordinate2D` object for the coordinate of the intersection
    public var coordinate: CLLocationCoordinate2D {
        return CLLocationCoordinate2D(latitude: self.latitude, longitude: self.longitude)
    }
    
    // MARK: Contructors
    
    /// Constructs an intersection given a GeoJsonFeature representing the intersection
    ///
    /// - Parameter feature: A GeoJsonFeature representing an intersection
    convenience init(feature: GeoJsonFeature) {
        self.init()
        
        for roadId in feature.osmIds {
            appendRoadID(roadId)
            
            self.key += String(roadId)
        }
        
        if let lat = feature.geometry?.point?[1] {
            latitude = lat
        }
        
        if let lon = feature.geometry?.point?[0] {
            longitude = lon
        }
        
        self.key += String(latitude) + String(longitude)
    }

    public func appendRoadID(_ roadID: String) {
        roadIds.append(IntersectionRoadId(withId: roadID))
    }
    
    // MARK: Methods
    
    /// Returns the names of properties which Realm should ignore
    ///
    /// - Returns: List of ignored properties
    public static override func ignoredProperties() -> [String] {
        return ["roads",
                "distinctRoads",
                "localizedRoadNames",
                "_localizedName",
                "localizedName",
                "location",
                "coordinate"]
    }
    
    /// Indicates which property represents the primary key of this object
    ///
    /// - Returns: The name of the property that represents the primary key of this object
    public override static func primaryKey() -> String {
        return "key"
    }
    
    /// Returns the localized name for the intersection, which contains the
    /// localized names of the intersecting roads.
    ///
    /// - Note: `excludedRoadName` will not be respected if it is the only road in the intersection name.
    ///         For example, if the intersection name and `excludedRoadName` is "Pike Street", the name
    ///         will not be excluded.
    ///
    /// - Parameter excludedRoadName: A road name to exclude from the intersection name.
    /// - Returns: The localized name for the intersection.
    @MainActor
    public func localizedName(excluding excludedRoadName: String? = nil) -> String {
        var localizedRoadNames = self.localizedRoadNames
        
        // Exclude road name if needed
        if let excludedRoadName = excludedRoadName {
            let excluded = localizedRoadNames.filter { $0 != excludedRoadName }
            
            if !excluded.isEmpty {
                localizedRoadNames = excluded
            }
        }
        
        guard !localizedRoadNames.isEmpty else {
            return RealmBackendSupportRuntime.localizedString("osm.tag.intersection")
        }
        
        let listFormatter = ListFormatter()
        listFormatter.locale = RealmBackendSupportRuntime.currentLocale()
        
        return listFormatter.string(from: localizedRoadNames) ?? RealmBackendSupportRuntime.localizedString("osm.tag.intersection")
    }
    
    @MainActor
    func includesRoad(withLocalizedName localizedName: String) -> Bool {
        return self.roads.contains { $0.localizedName == localizedName }
    }
    
}

// MARK: - Helper Methods

@MainActor
extension Intersection {
    
    /**
     This function resolves the following issue:
     In some cases, there could be multiple intersection objects representing the same intersection at a
     specific coordinate, but with different road objects.
     
     For example, the intersection at [40.755373, -73.987447](https://www.openstreetmap.org/node/42439972)
     which intersects 4 roads is represented by 3 objects, with the following road IDs:
     (167922070, 5673323)
     (167922070, 5673323, 195743209, 195743344)
     (167922070, 195743209)
     
     This function finds the intersection objects that represent the same coordinate and returns
     the one with the most roads.
     */
    public static func similarIntersectionWithMaxRoads(intersection: Intersection, intersections: [Intersection]) -> Intersection {
        guard intersections.count > 1 else {
            return intersection
        }
        
        let similarIntersections = intersections.filter { $0.coordinate == intersection.coordinate }
        guard similarIntersections.count > 1 else {
            return intersection
        }
        
        RealmBackendSupportRuntime.logIntersectionWarning("Intersection is represented with multiple objects (\(similarIntersections.count))")
        similarIntersections.forEach { (intersection) in
            RealmBackendSupportRuntime.logIntersectionWarning("Intersection ID \(intersection.key)")
        }
        
        guard let intersectionWithMostRoads = similarIntersections.max(by: { $0.roadKeys.count < $1.roadKeys.count }) else { return intersection }
        
        if intersection.key != intersectionWithMostRoads.key {
            IntersectionRuntime.didPreventMultipleIntersectionRepresentation(count: similarIntersections.count)
        }
        
        return intersectionWithMostRoads
    }
    
}

// MARK: - Road Direction Calculations

@MainActor
extension Intersection {
    
    /**
     Calculate the directions of all roads in the intersection, relative to a reference heading.
     The returned array is sorted by `Direction` enum order (behind, left, ahead, right, unknown)
     See `roadDirection()` for specific direction calculation info.
     */
    public func directions(relativeTo heading: CLLocationDirection) -> [RoadDirection]? {
        let roads = self.roads
        guard roads.count > 0 else { return nil }
        
        var directions: [RoadDirection] = []
        
        // Calculate the directions for each road (each one can have more than one direction)
        for road in roads {
            guard let roadDirections = self.directions(for: road, relativeTo: heading), roadDirections.count > 0 else {
                RealmBackendSupportRuntime.logIntersectionWarning("A road direction could not be computed for road with ID: \(road.key)")
                continue
            }
            
            for direction in roadDirections {
                // Check that we don't add the same road and direction twice.
                // For example, in some instances we can have (`Road A`, `left`) twice.
                guard directions.firstIndex(where: { $0.direction == direction.direction && $0.road.name == direction.road.name }) == nil else {
                    RealmBackendSupportRuntime.logIntersectionWarning("A road direction has been detected twice, excluding: (\(direction.road.name), \(direction.direction)).")
                    continue
                }
                
                directions.append(direction)
            }
        }
        
        return directions.sorted(by: RoadDirection.clockwiseSort)
    }
    
    /**
     Calculate the direction of a road in an intersection, relative to a reference heading.
     For example, if the reference heading is 90°, and the road's bearing is 180°, the road's direction will be `right`.
     */
    public func directions(for road: Road, relativeTo heading: CLLocationDirection) -> [RoadDirection]? {
        guard let roadCoordinates = road.coordinates, roadCoordinates.count > 1 else {
            RealmBackendSupportRuntime.logIntersectionInfo("Road coordinates not valid for road: \(road.name)")
            return nil
        }
        
        // The data in OSM is represented in a way that a road can "touch" an intersection in one of three ways:
        // (touch meaning where a road coordinate equals an intersection coordinate)
        //
        // 1. Road start (leading)
        // ---------
        // * →
        // ---------
        //
        // 2. Road end (trailing)
        // ---------
        //       ← *
        // ---------
        //
        // 3. Along the road (leading & trailing)
        // ---------
        //   ← * →
        // ---------
        
        // Get the intersection coordinate
        let intersectionCoordinate = self.coordinate
        
        // 1. Road start
        if intersectionCoordinate == roadCoordinates.first! {
            guard let bearing = road.bearing() else { return nil }
            let direction = Direction(from: heading, to: bearing, type: .leftRight)
            
            return [RoadDirection(road, bearing, direction)]
        }
        // 2. Road end
        else if intersectionCoordinate == roadCoordinates.last! {
            guard let bearing = road.bearing(reversedDirection: true) else { return nil }
            let direction = Direction(from: heading, to: bearing, type: .leftRight)
            
            return [RoadDirection(road, bearing, direction)]
        }
        // 3. Along the road
        else {
            // Find the intersection coordinate along the road
            guard let intersectionCoordinateIndex = roadCoordinates.firstIndex(of: intersectionCoordinate) else {
                // We did not find a match for the intersection coordinate
                // The road does not contain the intersection coordinate
                RealmBackendSupportRuntime.logIntersectionInfo("Could not find an intersection coordinate for road: \(road.name)")
                return nil
            }
            
            // We found the intersection coordinate
            // We now split the road in two in order to calculate each direction from the intersection coordinate
            
            // Create the paths for the leading and trailing directions
            let path1 = Array(roadCoordinates[intersectionCoordinateIndex...])
            let path2 = Array(roadCoordinates[...intersectionCoordinateIndex].reversed())
            
            var directions: [RoadDirection] = []
            
            // Calculate the bearing and direction of the first path
            if let path1Bearing = SSGeoPath.pathBearing(for: path1.map(\.ssGeoCoordinate),
                                                        maxDistance: SSGeoPath.maxDistanceForBearingCalculation) {
                let direction = Direction(from: heading, to: path1Bearing, type: .leftRight)
                directions.append(RoadDirection(road, path1Bearing, direction))
            }
            
            // Calculate the bearing and direction of the second path
            if let path2Bearing = SSGeoPath.pathBearing(for: path2.map(\.ssGeoCoordinate),
                                                        maxDistance: SSGeoPath.maxDistanceForBearingCalculation) {
                let direction = Direction(from: heading, to: path2Bearing, type: .leftRight)
                directions.append(RoadDirection(road, path2Bearing, direction))
            }
            
            return directions
        }
    }
    
}

// MARK: - Roundabout Calculations

@MainActor
extension Intersection {
    
    /// Indicating if the intersection is a part of a roundabout.
    /// Returns `true` if at least one of the roads is part of a roundabout.
    var isPartOfRoundabout: Bool {
        return !roundaboutRoads.isEmpty
    }
    
    /// Returns the roundabout object the intersection is a part of.
    /// - note: Only valid for intersections which are part of roundabouts.
    public var roundabout: Roundabout? {
        return Roundabout(intersection: self)
    }
    
    /// Returns the roads that connect to the intersection and are a part of a roundabout.
    var roundaboutRoads: [Road] {
        return self.roads.filter { $0.roundabout }
    }
    
}
