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
import SoundscapeIOSData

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

public final class Intersection: Object, Locatable, Localizable {
    
    // MARK: Types
    
    // MARK: Realm properties
    
    /// Synthesized primary key for this intersection
    @objc public dynamic var key: String = ""
    
    /// Array of the road POIs that meet at this intersection
    let roadIds = List<IntersectionRoadId>()
    
    /// Latitude of the intersection
    @objc private dynamic var latitudeStorage: CLLocationDegrees = 0.0
    
    /// Longitude of the intersection
    @objc private dynamic var longitudeStorage: CLLocationDegrees = 0.0
    
    // MARK: Non-Realm Properties
    
    /// The set of roads that participate in this intersection
    @MainActor
    public var roads: [Road] {
        roadKeys.compactMap { SpatialDataCache.road(withKey: $0) }
    }

    var latitude: CLLocationDegrees {
        get { latitudeStorage }
        set { latitudeStorage = newValue }
    }

    var longitude: CLLocationDegrees {
        get { longitudeStorage }
        set { longitudeStorage = newValue }
    }

    var roadKeys: [String] {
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
            _localizedName = localizedName(excluding: nil)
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

    @MainActor
    public static func synthesized(key: String,
                                   coordinate: CLLocationCoordinate2D,
                                   roadIDs: [String]) -> Intersection {
        let intersection = Intersection()
        intersection.key = key
        intersection.latitude = coordinate.latitude
        intersection.longitude = coordinate.longitude
        roadIDs.forEach(intersection.appendRoadID)
        return intersection
    }

    func appendRoadID(_ roadID: String) {
        roadIds.append(IntersectionRoadId(withId: roadID))
    }
    
    // MARK: Methods
    
    /// Returns the names of properties which Realm should ignore
    ///
    /// - Returns: List of ignored properties
    public static override func ignoredProperties() -> [String] {
        return ["roads",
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
    func localizedName(excluding excludedRoadName: String? = nil) -> String {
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
}

// MARK: - Helper Methods

@MainActor
extension Intersection {
    
}
