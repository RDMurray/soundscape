//
//  GDASpatialDataResultEntity.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation
import RealmSwift
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSData

class LocalizedString: Object {
    /// Lowercase ISO 639-1 alpha2 code (second column), or a lowercase ISO 639-2 code if an ISO 639-1 code doesn't exist.
    /// http://www.loc.gov/standards/iso639-2/php/code_list.php
    @objc dynamic var language: String = ""
    @objc dynamic var string: String = ""

    convenience init(language: String, string: String) {
        self.init()
    
        self.language = language
        self.string = string
    }
}

public final class GDASpatialDataResultEntity: Object {
    
    // MARK: - Realm properties
    
    @objc dynamic public internal(set) var key: String = UUID().uuidString
    @objc dynamic public var lastSelectedDate: Date?
    /// The default entity name
    @objc dynamic public internal(set) var name: String = ""
    /// Array of localized entity names. e.g. `["en": "Louvre Museum", "fr": "Musée du Louvre"]`
    let names = List<LocalizedString>()
    /// For some OSM entities (i.e. "Road", "Walking Path" and "Bus stop")
    /// we also store the type (i.e, "road", "walking_path", "bus_stop")
    /// so we can localize and display the name correctly.
    @objc dynamic var nameTag: String = ""
    /// "ref" stands for "reference" and is used for reference numbers or codes.
    /// Common for roads, highway exits, routes, etc. It is also used for shops and amenities
    /// that are numbered officially as part of a retail brand or network respectively.
    /// - note: https://wiki.openstreetmap.org/wiki/Key:ref
    @objc dynamic var ref: String = ""
    @objc dynamic public internal(set) var superCategory: String = SuperCategory.undefined.rawValue
    @objc dynamic var amenity: String!
    @objc dynamic var phone: String?
    @objc dynamic public internal(set) var addressLine: String?
    @objc dynamic var streetName: String?
    @objc dynamic var roundabout: Bool = false
    @objc dynamic var coordinatesJson: String?
    @objc dynamic var entrancesJson: String?
    @objc dynamic var dynamicURL: String?
    @objc dynamic var dynamicData: String?
    @objc private dynamic var latitudeStorage: CLLocationDegrees = 0.0
    @objc private dynamic var longitudeStorage: CLLocationDegrees = 0.0
    @objc dynamic var centroidLatitude: CLLocationDegrees = 0.0
    @objc dynamic var centroidLongitude: CLLocationDegrees = 0.0
    
    // MARK: - Computed & Non-Realm Properties
    
    var geometryType: SSDataContracts.GeometryType?

    /// Portable coordinate payload for cross-platform boundaries.
    var geoCoordinate: SSGeoCoordinate {
        SSGeoCoordinate(latitude: latitude, longitude: longitude)
    }

    var latitude: CLLocationDegrees {
        get { latitudeStorage }
        set { latitudeStorage = newValue }
    }

    var longitude: CLLocationDegrees {
        get { longitudeStorage }
        set { longitudeStorage = newValue }
    }
    
    private var _coordinates: [Any]?
    var coordinates: [Any]? {
        if _coordinates != nil {
            return _coordinates
        }
        
        // If there aren't coordinates, there is nothing to return
        guard let coordinatesJson = coordinatesJson, !coordinatesJson.isEmpty else {
                return nil
        }
        
        // Get the coordinates and the geometry type from the GeoJSON object
        let parsedCoordinates = GeoJSONGeometryParser.coordinates(geoJson: coordinatesJson)
        
        if let geometryType = parsedCoordinates.type {
            self.geometryType = geometryType
        }
        
        _coordinates = parsedCoordinates.points
        
        return _coordinates
    }

    private var _entrances: [POI]?
    @MainActor
    var entrances: [POI]? {
        if _entrances != nil {
            return _entrances
        }
        
        // Only POIs with non-point geometries can have entrances
        guard coordinates != nil,
            let jsonData = entrancesJson?.data(using: .utf8) else {
            return nil
        }
        
        guard let entranceIDs = try? JSONSerialization.jsonObject(with: jsonData) as? [String] else {
            return nil
        }
        
        var entranceObjects: [POI] = []
        for entranceID in entranceIDs {
            if let entrance = GRDBSpatialCacheMaintenanceService().resolvedPointOfInterest(byKey: entranceID) {
                entranceObjects.append(entrance)
            }
        }
        
        _entrances = entranceObjects
        
        return _entrances
    }
    
    // MARK: - Realm Related
    
    /// Indicates which property represents the primary key of this object
    public override static func primaryKey() -> String {
        return "key"
    }
    
    /// Returns the names of properties which Realm should ignore
    public static override func ignoredProperties() -> [String] {
        return ["geometryType",
                "_coordinates",
                "coordinates",
                "_entrances",
                "entrances"]
    }
    
    // MARK: - Initialization
    
    convenience init(id: String, parameters: LocationParameters) {
        self.init()
        
        key = id
        name = parameters.name
        self.latitude = parameters.coordinate.latitude
        self.longitude = parameters.coordinate.longitude
        centroidLatitude = parameters.coordinate.latitude
        centroidLongitude = parameters.coordinate.longitude
        superCategory = SuperCategory.undefined.rawValue
        amenity = ""
        addressLine = parameters.address
    }
    
    convenience init?(feature: GeoJsonFeature, key: String? = nil) {
        self.init()
        
        if let key = key {
            self.key = key
        } else if let firstId = feature.osmIds.first {
            self.key = firstId
        } else {
            return nil
        }
        
        guard !self.key.isEmpty else {
            return nil
        }
        
        superCategory = feature.superCategory.rawValue
        amenity = feature.value
        
        if let featureName = feature.name {
            name = featureName
        }
        
        if let localizedNames = feature.names, !localizedNames.isEmpty {
            for (language, name) in localizedNames {
                self.names.append(LocalizedString(language: language, string: name))
            }
        }
        
        if let nameTag = feature.nameTag, !nameTag.isEmpty {
            self.nameTag = nameTag
        }
        
        if let ref = feature.ref, !ref.isEmpty {
            self.ref = ref
        }
        
        // Set geolocation information
        if let geometry = feature.geometry {
            if geometry.type == .point, let point = geometry.point, point.count > 1 {
                latitude = point[1]
                longitude = point[0]
            } else {
                coordinatesJson = geometry.coordinateJSON
            }
            
            if let centroid = geometry.centroid {
                centroidLatitude = centroid[1]
                centroidLongitude = centroid[0]
            } else {
                centroidLatitude = latitude
                centroidLongitude = longitude
            }
        }
        
        // Road specific metadata
        
        roundabout = feature.isRoundabout
        
        // Set additional meta data
        
        if let dynamicURLProp = feature.properties["blind:website:en"] {
            dynamicURL = dynamicURLProp
        }
        
        if let phoneProp = feature.properties["phone"] {
            phone = phoneProp
        }
        
        if let streetNameProp = feature.properties["addr:street"] {
            streetName = streetNameProp
            
            if let streetNumProp = feature.properties["addr:housenumber"] {
                addressLine = streetNumProp + " " + streetNameProp
            }
        }
    }
    
    // MARK: - Geometries
    
    /// Returns whether a coordinate lies inside the entity.
    /// - note: This is only valid for entities that contain geometries, such as buildings.
    func contains(location: CLLocationCoordinate2D) -> Bool {
        guard let points = self.coordinates as? SSDataContracts.GAMultiLine else { return false }
        guard let polygon = points.first?.map({ SSGeoCoordinate(latitude: $0[1], longitude: $0[0]) }),
              !polygon.isEmpty else {
            return false
        }

        return SSGeoMercator.contains(location.ssGeoCoordinate, in: polygon, zoom: 16)
    }
    
    // MARK: `NSObject`
    
    public override var description: String {
        return "{\tName: \(name)\n\tID: \(key)"
    }
    
}

extension GDASpatialDataResultEntity: EntityParameterRepresentablePOI {
    public var entityParametersForSerialization: EntityParameters? {
        EntityParameters(source: .osm, lookupInformation: key)
    }
}
