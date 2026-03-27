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

public final class Intersection: Object {
    
    // MARK: Types
    
    // MARK: Realm properties
    
    /// Synthesized primary key for this intersection
    @objc public internal(set) dynamic var key: String = ""
    
    /// Array of the road POIs that meet at this intersection
    let roadIds = List<IntersectionRoadId>()
    
    /// Latitude of the intersection
    @objc private dynamic var latitudeStorage: CLLocationDegrees = 0.0
    
    /// Longitude of the intersection
    @objc private dynamic var longitudeStorage: CLLocationDegrees = 0.0
    
    // MARK: Non-Realm Properties
    
    /// The set of roads that participate in this intersection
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
        return ["roadKeys",
                "coordinate"]
    }
    
    /// Indicates which property represents the primary key of this object
    ///
    /// - Returns: The name of the property that represents the primary key of this object
    public override static func primaryKey() -> String {
        return "key"
    }
    
}

extension Intersection {
    public var readModel: SoundscapeIOSData.Intersection {
        SoundscapeIOSData.Intersection(key: key, coordinate: coordinate, roadKeys: roadKeys)
    }
}
