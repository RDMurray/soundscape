//
//  TileData.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import SSDataContracts
import SSDataDomain
import SoundscapeIOSData

/// Point is a class that acts like CLLocationCoordinate2D, but it is hashable. This
/// class is only intended for use in TileData.findIntersections(...), hence the
/// fileprivate access specifier.
private class Point: Hashable {
    // MARK: Properties
    let lat: Double
    let lon: Double
    
    var description: String {
        return String(format: "(%.7f,%.7f)", self.lat, self.lon)
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(description)
    }
    
    // MARK: Initializers
    
    init(latitude: Double, longitude: Double) {
        self.lat = latitude
        self.lon = longitude
    }
    
    // MARK: Static functions
    static func == (lhs: Point, rhs: Point) -> Bool {
        return lhs.description == rhs.description
    }
}

/// TileData is a model object for storing all of the POI data belonging to a single
/// vector tile. It stores POIs, roads, and intersections in separate arrays allowing for
/// simple access to the fundamentally different types of OSM data.
public final class TileData: NSObject {
    @objc dynamic var quadkey = ""
    var pois: [GDASpatialDataResultEntity] = []
    var roads: [GDASpatialDataResultEntity] = []
    var paths: [GDASpatialDataResultEntity] = []
    var intersections: [Intersection] = []
    @objc dynamic var etag = ""
    @objc dynamic var ttl = Date(timeIntervalSinceNow: 7 * 24 * 60 * 60)
    
    static var ttlLength: TimeInterval {
        7 * 24 * 60 * 60
    }
    
    var tile: VectorTile {
        return VectorTile(quadKey: quadkey)
    }

    public var pointOfInterestEntities: [GDASpatialDataResultEntity] {
        pois
    }

    public var roadEntities: [GDASpatialDataResultEntity] {
        roads
    }

    public var intersectionEntities: [Intersection] {
        intersections
    }

    public override init() {
        super.init()
    }

    func isExpired(at referenceDate: Date = Date()) -> Bool {
        ttl <= referenceDate
    }

    func refreshExpiration() {
        ttl = Date(timeIntervalSinceNow: Self.ttlLength)
    }

    func expire() {
        ttl = Date(timeIntervalSinceNow: -1)
    }

    static func make(withParsedData json: [String: Any],
                     quadkey: String,
                     etag: String,
                     superCategories: SuperCategories) -> TileData {
        TileData(withParsedData: json, quadkey: quadkey, etag: etag, superCategories: superCategories)
    }

    convenience init(withParsedData json: [String: Any], quadkey: String, etag: String, superCategories: SuperCategories) {
        self.init()
        
        // Get the vector tile info
        self.quadkey = quadkey
        
        // Update the TTL based on the `ttlLength` property
        refreshExpiration()
        
        // Store the etag for checking future updates
        self.etag = etag
        
        let parsedPayload = SpatialTileSnapshotBuilder.parsedPayload(from: json, superCategories: superCategories)
        pois.append(contentsOf: parsedPayload.pointsOfInterest)
        roads.append(contentsOf: parsedPayload.roads)
        paths.append(contentsOf: parsedPayload.paths)
        intersections.append(contentsOf: parsedPayload.intersections)
    }
}
