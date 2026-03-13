//
//  SpatialDataCache.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import RealmSwift
import MapKit
import SSDataContracts
import SSDataDomain
import SoundscapeIOSData

@MainActor
public enum SpatialDataCacheRuntime {
    enum TileFetchStatus: Int {
        case missing
        case stale
        case current
    }

    struct TileEntities {
        let pointOfInterestEntities: [GDASpatialDataResultEntity]
        let roadEntities: [GDASpatialDataResultEntity]
        let intersectionEntities: [Intersection]

        init(pointOfInterestEntities: [GDASpatialDataResultEntity],
             roadEntities: [GDASpatialDataResultEntity],
             intersectionEntities: [Intersection]) {
            self.pointOfInterestEntities = pointOfInterestEntities
            self.roadEntities = roadEntities
            self.intersectionEntities = intersectionEntities
        }
    }

    struct ReferenceEntityData {
        let poi: POI
        let entityKey: String?
        let isTemporary: Bool
        let nickname: String?
        let estimatedAddress: String?

        init(
            poi: POI,
            entityKey: String?,
            isTemporary: Bool,
            nickname: String?,
            estimatedAddress: String?
        ) {
            self.poi = poi
            self.entityKey = entityKey
            self.isTemporary = isTemporary
            self.nickname = nickname
            self.estimatedAddress = estimatedAddress
        }
    }

    struct SpatialDataViewInputs {
        let tileData: [TileData]
        let markedPoints: [ReferenceEntity]
        let genericLocations: [POI]

        init(tileData: [TileData],
             markedPoints: [ReferenceEntity],
             genericLocations: [POI]) {
            self.tileData = tileData
            self.markedPoints = markedPoints
            self.genericLocations = genericLocations
        }
    }

    struct Integration {
        var didMissGeocodeCoordinateResults: () -> Void
        var configureDefaults: @MainActor () -> Void
        var roadByKey: @MainActor (String?) -> Road?
        var poiByKey: @MainActor (String?) -> POI?
        var intersectionByKey: @MainActor (String?) -> Intersection?
        var fetchEstimatedAddress: @MainActor (CLLocation, @escaping (EstimatedAddressReadData?) -> Void) -> Void
        var referenceEntityByID: @MainActor (String) -> ReferenceEntityData?
        var tileFetchStatus: @MainActor (VectorTile) throws -> TileFetchStatus
        var replaceTile: @MainActor (VectorTile, TileData) throws -> Void
        var extendTileExpiration: @MainActor (VectorTile) throws -> Void
        var expireAllTiles: @MainActor () throws -> Void

        static func backendDefaults(
            didMissGeocodeCoordinateResults: @escaping () -> Void = {
                SpatialDataCacheRuntime.debugAssertUnconfigured(#function)
            }
        ) -> Self {
            Self(
                didMissGeocodeCoordinateResults: {
                    didMissGeocodeCoordinateResults()
                },
                configureDefaults: {
                    SpatialDataCache.useDefaultSearchProviders()
                    SpatialDataCache.useDefaultGeocoder()
                },
                roadByKey: { key in
                    guard let key else {
                        return nil
                    }

                    return SpatialDataCache.road(withKey: key)
                },
                poiByKey: { key in
                    guard let key else {
                        return nil
                    }

                    return SpatialDataCache.searchByKey(key: key)
                },
                intersectionByKey: { key in
                    guard let key else {
                        return nil
                    }

                    return SpatialDataCache.intersectionByKey(key)
                },
                fetchEstimatedAddress: { location, completion in
                    SpatialDataCache.fetchEstimatedAddress(location: location) { address in
                        completion(address?.estimatedAddressReadData)
                    }
                },
                referenceEntityByID: { id in
                    ReferenceEntityLookup.snapshot(byID: id).map {
                        ReferenceEntityData(
                            poi: $0.poi,
                            entityKey: $0.entityKey,
                            isTemporary: $0.isTemporary,
                            nickname: $0.nickname,
                            estimatedAddress: $0.estimatedAddress
                        )
                    }
                },
                tileFetchStatus: { tile in
                    try autoreleasepool {
                        let cache = try RealmHelper.getCacheRealm()

                        guard let cachedTile = cache.object(ofType: TileData.self, forPrimaryKey: tile.quadKey) else {
                            return .missing
                        }

                        return cachedTile.isExpired() ? .stale : .current
                    }
                },
                replaceTile: { tile, data in
                    try autoreleasepool {
                        let cache = try RealmHelper.getCacheRealm()

                        if let existingTile = cache.object(ofType: TileData.self, forPrimaryKey: tile.quadKey) {
                            try cache.write {
                                cache.delete(existingTile.intersectionEntities)
                            }
                        }

                        try cache.write {
                            cache.add(data, update: .modified)
                        }
                    }
                },
                extendTileExpiration: { tile in
                    try autoreleasepool {
                        let cache = try RealmHelper.getCacheRealm()

                        guard let existingTile = cache.object(ofType: TileData.self, forPrimaryKey: tile.quadKey) else {
                            return
                        }

                        try cache.write {
                            existingTile.refreshExpiration()
                        }
                    }
                },
                expireAllTiles: {
                    try autoreleasepool {
                        let cache = try RealmHelper.getCacheRealm()
                        let tiles = cache.objects(TileData.self)

                        try cache.write {
                            for tile in tiles {
                                tile.expire()
                            }
                        }
                    }
                }
            )
        }
    }

    private static var integration = Integration.backendDefaults()

    static func configure(with integration: Integration) {
        self.integration = integration
    }

    static func resetForTesting() {
        integration = .backendDefaults()
    }

    static func didMissGeocodeCoordinateResults() {
        integration.didMissGeocodeCoordinateResults()
    }

    public static func configureDefaults() {
        integration.configureDefaults()
    }

    static func currentCacheFileURL() -> URL? {
        RealmHelper.cacheConfig.fileURL
    }

    static func rotateCacheFile() {
        RealmHelper.incrementCacheConfig()
    }

    static func prepareCacheReset() -> URL? {
        let fileURL = currentCacheFileURL()
        rotateCacheFile()
        return fileURL
    }

    public static func clearCacheFiles() -> Bool {
        guard let fileURL = prepareCacheReset() else {
            return false
        }

        let realmFiles = [fileURL,
                          fileURL.appendingPathExtension("lock"),
                          fileURL.appendingPathExtension("management"),
                          fileURL.appendingPathExtension("note")]

        var failed = false

        for url in realmFiles {
            do {
                try FileManager.default.removeItem(at: url)
            } catch {
                failed = true
            }
        }

        return !failed
    }

    static func road(by key: String?) -> Road? {
        integration.roadByKey(key)
    }

    public static func poi(by key: String?) -> POI? {
        integration.poiByKey(key)
    }

    static func makeTileData(withParsedData json: [String: Any],
                             quadkey: String,
                             etag: String,
                             superCategories: SuperCategories) -> TileData {
        TileData.make(withParsedData: json,
                      quadkey: quadkey,
                      etag: etag,
                      superCategories: superCategories)
    }

    public static func storeFetchedTile(_ tile: VectorTile,
                                        parsedData json: [String: Any],
                                        etag: String,
                                        superCategories: SuperCategories) throws {
        try replaceTile(tile,
                        with: makeTileData(withParsedData: json,
                                           quadkey: tile.quadKey,
                                           etag: etag,
                                           superCategories: superCategories))
    }

    public static func intersection(by key: String?) -> Intersection? {
        integration.intersectionByKey(key)
    }

    public static func fetchEstimatedAddress(for location: CLLocation, completion: @escaping (EstimatedAddressReadData?) -> Void) {
        integration.fetchEstimatedAddress(location, completion)
    }

    static func referenceEntity(byID id: String) -> ReferenceEntityData? {
        integration.referenceEntityByID(id)
    }

    public static func referenceEntityPOI(byID id: String) -> POI? {
        referenceEntity(byID: id)?.poi
    }

    public static func referenceEntityKey(byID id: String) -> String? {
        referenceEntity(byID: id)?.entityKey
    }

    public static func referenceEntityIsTemporary(byID id: String) -> Bool {
        referenceEntity(byID: id)?.isTemporary ?? false
    }

    public static func referenceEntityNickname(byID id: String) -> String? {
        referenceEntity(byID: id)?.nickname
    }

    public static func referenceEntityEstimatedAddress(byID id: String) -> String? {
        referenceEntity(byID: id)?.estimatedAddress
    }

    static func tileFetchStatus(for tile: VectorTile) throws -> TileFetchStatus {
        try integration.tileFetchStatus(tile)
    }

    public static func tileFetchStatusCode(for tile: VectorTile) throws -> Int {
        try tileFetchStatus(for: tile).rawValue
    }

    static func replaceTile(_ tile: VectorTile, with data: TileData) throws {
        try integration.replaceTile(tile, data)
    }

    static func extendTileExpiration(for tile: VectorTile) throws {
        try integration.extendTileExpiration(tile)
    }

    public static func refreshCachedTile(_ tile: VectorTile) throws {
        try extendTileExpiration(for: tile)
    }

    static func expireAllTiles() throws {
        try integration.expireAllTiles()
    }

    public static func expireCachedTiles() throws {
        try expireAllTiles()
    }

    static func referenceEntities(near coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity] {
        SpatialDataCache.referenceEntitiesNear(coordinate, range: range).map(\.domainEntity)
    }

    public static func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity] {
        referenceEntities(near: coordinate, range: range)
    }

    static func genericLocationsNearby(_ location: CLLocation, range: CLLocationDistance?) -> [POI] {
        SpatialDataCache.genericLocationsNear(location, range: range)
    }

    static func tiles(forDestinations: Bool, forReferences: Bool, at zoomLevel: UInt, destinationCoordinate: CLLocationCoordinate2D? = nil) -> Set<VectorTile> {
        SpatialDataCache.tiles(forDestinations: forDestinations,
                               forReferences: forReferences,
                               at: zoomLevel,
                               destinationCoordinate: destinationCoordinate)
    }

    public static func trackedTiles(at zoomLevel: UInt,
                                    destinationCoordinate: CLLocationCoordinate2D? = nil) -> Set<VectorTile> {
        tiles(forDestinations: true,
              forReferences: true,
              at: zoomLevel,
              destinationCoordinate: destinationCoordinate)
    }

    static func tileData(for tiles: [VectorTile]) -> [TileData] {
        SpatialDataCache.tileData(for: tiles)
    }

    public static func tileData(around location: CLLocation,
                                radius: CLLocationDistance,
                                zoomLevel: UInt) -> [TileData] {
        tileData(for: VectorTile.tilesForRegion(location, radius: radius, zoom: zoomLevel))
    }

    public static func genericLocations(near location: CLLocation,
                                        range: CLLocationDistance?) -> [POI] {
        genericLocationsNearby(location, range: range)
    }

    static func spatialDataViewInputs(around location: CLLocation,
                                      radius: CLLocationDistance,
                                      zoomLevel: UInt) -> SpatialDataViewInputs {
        SpatialDataViewInputs(tileData: tileData(around: location,
                                                 radius: radius,
                                                 zoomLevel: zoomLevel),
                              markedPoints: referenceEntities(near: location.coordinate,
                                                              range: radius),
                              genericLocations: genericLocationsNearby(location,
                                                                      range: radius))
    }

    static func tileEntities(in tile: TileData) -> TileEntities {
        TileEntities(pointOfInterestEntities: Array(tile.pois),
                     roadEntities: Array(tile.roads),
                     intersectionEntities: Array(tile.intersections))
    }

    public static func pointOfInterestEntities(in tile: TileData) -> [GDASpatialDataResultEntity] {
        tileEntities(in: tile).pointOfInterestEntities
    }

    public static func roadEntities(in tile: TileData) -> [GDASpatialDataResultEntity] {
        tileEntities(in: tile).roadEntities
    }

    public static func intersectionEntities(in tile: TileData) -> [Intersection] {
        tileEntities(in: tile).intersectionEntities
    }

    nonisolated public static func cachedTileETag(for tile: VectorTile) throws -> String {
        try OSMTileCacheLookup.etag(for: tile)
    }

    nonisolated private static func debugAssertUnconfigured(_ method: StaticString) {
#if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            assertionFailure("SpatialDataCacheRuntime is unconfigured when calling \(method)")
        }
#endif
    }
}


extension OSMTileCacheLookup {
    static func etag(for tile: VectorTile) throws -> String {
        try autoreleasepool {
            let cache = try RealmHelper.getCacheRealm()
            return cache.object(ofType: TileData.self, forPrimaryKey: tile.quadKey)?.etag ?? ""
        }
    }
}

extension GDASpatialDataResultEntity {
    @MainActor
    static func addOrUpdateSpatialCacheEntity(id: String, parameters: LocationParameters) throws -> GDASpatialDataResultEntity {
        let entity = GDASpatialDataResultEntity(id: id, parameters: parameters)

        try autoreleasepool {
            let cache = try RealmHelper.getCacheRealm()

            try cache.write {
                cache.add(entity, update: .modified)
            }
        }

        return entity
    }
}

extension SpatialDataCache {
    struct Predicates {
        
        static func nickname(_ text: String) -> NSPredicate {
            return NSPredicate(format: "nickname CONTAINS[c] %@", text)
        }
        
        static let lastSelectedDate = NSPredicate(format: "lastSelectedDate != NULL")
        
        static func distance(_ coordinate: CLLocationCoordinate2D,
                             span: CLLocationDistance? = nil,
                             latKey: String = "centroidLatitude",
                             lonKey: String = "centroidLongitude") -> NSPredicate {
            let range = span ?? SpatialDataDefaults.cacheDistance * 2
            
            return NSPredicate(centerCoordinate: coordinate,
                               span: range, /* `span` is the diameter */
                               latitudeKey: latKey,
                               longitudeKey: lonKey)
        }

        static func isTemporary(_ flag: Bool) -> NSPredicate {
            return NSPredicate(format: "isTemp = %@", NSNumber(value: flag))
        }
    }
}

@MainActor
extension GenericLocationSearchProvider {
    func search(byKey key: String) -> POI? {
        autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                RealmBackendSupportRuntime.logSpatialDataError("Search by Key Error - Cannot get database Realm")
                return nil
            }

            return database.object(ofType: RealmReferenceEntity.self, forPrimaryKey: key)?.getPOI()
        }
    }

    func objects(predicate: NSPredicate) -> [POI] {
        autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                return []
            }

            // Generic locations are persisted markers without an underlying entity key.
            let entityPredicate = NSPredicate(format: "entityKey == nil AND isTemp == false")
            let predicates = NSCompoundPredicate(andPredicateWithSubpredicates: [entityPredicate, predicate])

            return database.objects(RealmReferenceEntity.self).filter(predicates).map { $0.getPOI() }
        }
    }
}

@MainActor
extension OSMPOISearchProvider {
    func search(byKey key: String) -> POI? {
        autoreleasepool {
            guard let cache = try? RealmHelper.getCacheRealm() else {
                RealmBackendSupportRuntime.logSpatialDataError("Search by Key Error - Cannot get cache Realm")
                return nil
            }

            return cache.object(ofType: GDASpatialDataResultEntity.self, forPrimaryKey: key)
        }
    }

    func objects(predicate: NSPredicate) -> [POI] {
        autoreleasepool {
            guard let cache = try? RealmHelper.getCacheRealm() else {
                return []
            }

            return Array(cache.objects(GDASpatialDataResultEntity.self).filter(predicate))
        }
    }
}

@MainActor
extension AddressSearchProvider {
    func search(byKey key: String) -> POI? {
        autoreleasepool {
            guard let cache = try? RealmHelper.getCacheRealm() else {
                RealmBackendSupportRuntime.logSpatialDataError("Search by Key Error - Cannot get cache Realm")
                return nil
            }

            return cache.object(ofType: Address.self, forPrimaryKey: key).map { $0 as any POI }
        }
    }

    func objects(predicate: NSPredicate) -> [POI] {
        autoreleasepool {
            guard let cache = try? RealmHelper.getCacheRealm() else {
                RealmBackendSupportRuntime.logSpatialDataError("Object Search Error - Cannot get cache Realm")
                return []
            }

            return cache.objects(Address.self).filter(predicate).map { $0 as any POI }
        }
    }
}

@MainActor
class SpatialDataCache: NSObject {
    
    // MARK: Geocoders
    
    private static var geocoder: Geocoder?
    
    @MainActor
    static func useDefaultGeocoder() {
        self.geocoder = Geocoder(geocoder: CLGeocoder())
    }
    
    @MainActor
    static func register(geocoder: AddressGeocoderProtocol) {
        self.geocoder = Geocoder(geocoder: geocoder)
    }
    
    // MARK: Search Providers
    
    private static var poiSearchProviders: [POISearchProviderProtocol] = []
    private static let osmPoiSearchProvider = OSMPOISearchProvider()
    
    static func useDefaultSearchProviders() {
        register(provider: osmPoiSearchProvider)
        register(provider: AddressSearchProvider())
        register(provider: GenericLocationSearchProvider())
    }
    
    static func register(provider: POISearchProviderProtocol) {
        guard !poiSearchProviders.contains(where: { $0.providerName == provider.providerName }) else {
            return
        }
        
        poiSearchProviders.append(provider)
    }
    
    static func removeAllProviders() {
        poiSearchProviders = []
    }
 
    // MARK: Realm Search
    
    fileprivate static func objectsFromAllProviders(predicate: NSPredicate) -> [POI] {
        var pois: [POI] = []
        
        for provider in poiSearchProviders {
            let providerPOIs = provider.objects(predicate: predicate)
            pois.append(contentsOf: providerPOIs)
        }
        
        return pois
    }
    
    static func genericLocationsNear(_ location: CLLocation, range: CLLocationDistance? = nil) -> [POI] {
        guard let index = poiSearchProviders.firstIndex(where: { $0.providerName == "GenericLocationSearchProvider" }) else {
            return []
        }
        
        let predicate = Predicates.distance(location.coordinate,
                                            span: range != nil ? range! * 2 : nil,
                                            latKey: "latitude",
                                            lonKey: "longitude")
        
        return poiSearchProviders[index].objects(predicate: predicate)
    }
    
    /// Search all registered providers for a POI with the given key.
    ///
    /// Returns nil when providers have not yet been configured, so runtime
    /// callers can safely resolve coordinate-only fallbacks without requiring
    /// bootstrap ordering guarantees.
    static func searchByKey(key: String) -> POI? {
        guard !poiSearchProviders.isEmpty else {
            return nil
        }

        for provider in poiSearchProviders {
            if let poi = provider.search(byKey: key) {
                return poi
            }
        }

        return nil
    }

    // MARK: Road Entities

    static func road(withKey key: String) -> Road? {
        return osmPoiSearchProvider.search(byKey: key) as? Road
    }
    
    static func roads(withPredicate predicate: NSPredicate) -> [Road]? {
        return osmPoiSearchProvider.objects(predicate: predicate) as? [Road]
    }
    
    // MARK: Routes

    private static func realmRouteByKey(_ key: String) -> RealmRoute? {
        return autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                return nil
            }
            
            return database.object(ofType: RealmRoute.self, forPrimaryKey: key)
        }
    }

    static func routeByKey(_ key: String) -> Route? {
        realmRouteByKey(key)?.domainModel
    }

    private static func realmRoutes(withPredicate predicate: NSPredicate? = nil) -> [RealmRoute] {
        return autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                return []
            }
            
            let results: Results<RealmRoute>
            
            if let predicate = predicate {
                results = database.objects(RealmRoute.self).filter(predicate)
            } else {
                results = database.objects(RealmRoute.self)
            }
            
            return Array(results)
        }
    }

    static func routes(withPredicate predicate: NSPredicate? = nil) -> [Route] {
        realmRoutes(withPredicate: predicate).map(\.domainModel)
    }
    
    /// Loops through all Routes with `isNew == true` and sets `isNew` to false
    static func clearNewRoutes() throws {
        let newRoutes = realmRoutes(withPredicate: NSPredicate(format: "isNew == true"))

        try autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                return
            }
            
            try database.write {
                for route in newRoutes {
                    route.isNew = false
                }
            }
        }
    }
    
    static func routesNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [Route] {
        let predicate = Predicates.distance(coordinate, span: range * 2, latKey: "firstWaypointLatitude", lonKey: "firstWaypointLongitude")
        return routes(withPredicate: predicate)
    }
    
    static func routesContaining(markerId: String) -> [Route] {
        let predicate = NSPredicate(format: "SUBQUERY(waypoints, $waypoint, $waypoint.markerId == %@).@count > 0", markerId)
        return routes(withPredicate: predicate)
    }
    
    // MARK: Reference Entities
    
    static func containsReferenceEntity(withKey key: String) -> Bool {
        return referenceEntityByKey(key) != nil
    }
    
    static func referenceEntities(with predicate: NSPredicate) -> [RealmReferenceEntity] {
        return autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                return []
            }
            
            return Array(database.objects(RealmReferenceEntity.self).filter(predicate))
        }
    }
    
    ///
    /// Returns reference entity objects where `object.isTemp == isTemp`
    ///
    /// Parameter: isTemp true if the returned objects should be marked as temporary and  false if the returned objects should not be marked as temporary
    ///
    static func referenceEntities(isTemp: Bool = false) -> [RealmReferenceEntity] {
        return referenceEntities(with: Predicates.isTemporary(isTemp))
    }
    
    static func referenceEntityByKey(_ key: String) -> RealmReferenceEntity? {
        return autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                return nil
            }
            
            return database.object(ofType: RealmReferenceEntity.self, forPrimaryKey: key)
        }
    }
    
    static func referenceEntityByEntityKey(_ key: String) -> RealmReferenceEntity? {
        return referenceEntities(with: NSPredicate(format: "entityKey = %@", key)).first ?? referenceEntityByKey(key)
    }
    
    ///
    /// Returns reference entity objects near the given coordinate and with the expected `isTemp` value (if expected value is provided)
    ///
    /// Parameters:
    /// - coordinate returns objects near the given coordiante
    /// - isTemp `nil` if objects should not be filtered by `isTemp`,  true if the returned objects should be marked as temporary and  false if the returned objects should not be marked as temporary
    ///
    static func referenceEntityByLocation(_ coordinate: CLLocationCoordinate2D, isTemp: Bool? = false) -> RealmReferenceEntity? {
        return referenceEntitiesNear(coordinate, range: 1.0, isTemp: isTemp).first
    }
    
    ///
    /// Returns reference entity objects near the given location and with the expected `isTemp` value (if expected value is provided)
    ///
    /// Parameters:
    /// - location returns objects near the given location
    /// - isTemp `nil` if objects should not be filtered by `isTemp`,  true if the returned objects should be marked as temporary and  false if the returned objects should not be marked as temporary
    ///
    static func referenceEntityByGenericLocation(_ location: GenericLocation, isTemp: Bool? = false) -> RealmReferenceEntity? {
        return referenceEntityByLocation(location.location.coordinate, isTemp: isTemp)
    }
    
    ///
    /// Returns reference entity objects near the given coordinate and with the expected `isTemp` value (if expected value is provided)
    ///
    /// Parameters:
    /// - coordinate returns objects near the given coordiante
    /// - range search distance in meters
    /// - isTemp `nil` if objects should not be filtered by `isTemp`,  true if the returned objects should be marked as temporary and  false if the returned objects should not be marked as temporary
    ///
    static func referenceEntitiesNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance, isTemp: Bool? = false) -> [RealmReferenceEntity] {
        var predicate: NSPredicate
        
        if let isTemp = isTemp {
            predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                Predicates.distance(coordinate, span: range * 2, latKey: "latitude", lonKey: "longitude"),
                Predicates.isTemporary(isTemp)
            ])
        } else {
            predicate = Predicates.distance(coordinate, span: range * 2, latKey: "latitude", lonKey: "longitude")
        }
        
        return referenceEntities(with: predicate)
    }
    
    /// Loops through all ReferenceEntities with `isNew == true` and sets `isNew` to false
    static func clearNewReferenceEntities() throws {
        let newReferenceEntities = referenceEntities(with: NSPredicate(format: "isNew == true"))

        try autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                return
            }
            
            try database.write {
                for entity in newReferenceEntities {
                    entity.isNew = false
                }
            }
        }
    }
    
    // MARK: Intersection Entities
    
    static func intersectionEntities(with predicate: NSPredicate) -> [Intersection] {
        return autoreleasepool {
            guard let database = try? RealmHelper.getCacheRealm() else {
                return []
            }
            
            return Array(database.objects(Intersection.self).filter(predicate))
        }
    }
    
    static func intersectionByKey(_ key: String) -> Intersection? {
        return autoreleasepool {
            guard let database = try? RealmHelper.getCacheRealm() else {
                return nil
            }
            
            return database.object(ofType: Intersection.self, forPrimaryKey: key)
        }
    }
    
    /// Returns all the intersections that connect to a given road
    static func intersections(forRoadKey roadKey: String) -> [Intersection]? {
        return intersections(forRoadKey: roadKey, inRegion: nil)
    }
    
    /// Returns all the intersections that connect to a given road
    static func intersection(forRoadKey roadKey: String, atCoordinate coordinate: CLLocationCoordinate2D) -> Intersection? {
        return intersections(forRoadKey: roadKey)?.first(where: { $0.coordinate.approximatelyEquals(coordinate) })
    }
    
    /// Returns all the intersections that connect to a given road, within a region.
    static func intersections(forRoadKey roadKey: String, inRegion region: MKCoordinateRegion?) -> [Intersection]? {
        let roadsPredicate = NSPredicate(format: "ANY roadIds.id == '\(roadKey)'")
        
        let predicate: NSPredicate
        
        if let region = region {
            let regionPredicate = NSPredicate(region: region)
            predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [regionPredicate, roadsPredicate])
        } else {
            predicate = roadsPredicate
        }
        
        return intersectionEntities(with: predicate)
    }
    
    // MARK: VectorTile Tools
    
    @MainActor
    static func tiles(forDestinations: Bool, forReferences: Bool, at zoomLevel: UInt, destinationCoordinate: CLLocationCoordinate2D? = nil) -> Set<VectorTile> {
        var tiles: Set<VectorTile> = []
        
        if forReferences {
            let porTiles = SpatialDataCache.tilesForReferenceEntities(at: zoomLevel)
            for porTile in porTiles {
                tiles.insert(porTile)
            }
        }
        
        if forDestinations, let destinationCoordinate {
            tiles.insert(VectorTile(latitude: destinationCoordinate.latitude,
                                    longitude: destinationCoordinate.longitude,
                                    zoom: zoomLevel))
        }
        
        return tiles
    }
    
    static func tilesForReferenceEntities(at zoomLevel: UInt) -> Set<VectorTile> {
        let referenceEntities = SpatialDataCache.referenceEntities()
        let tiles = referenceEntities.map { VectorTile(latitude: $0.latitude, longitude: $0.longitude, zoom: zoomLevel) }
        return Set(tiles)
    }
    
    static func tileData(for tiles: [VectorTile]) -> [TileData] {
        do {
            let cache = try RealmHelper.getCacheRealm()
            return Array(cache.objects(TileData.self).filter(NSPredicate(format: "quadkey IN %@", tiles.map({ $0.quadKey }))))
        } catch {
            return []
        }
    }
    
    // MARK: POI Type
    
    static func isAddress(poi: POI) -> Bool {
        return poi as? Address != nil
    }
    
    // MARK: Search by POI Characteristic
    
    private static func lastSelectedObjects() -> [POI] {
        let predicate: NSPredicate = Predicates.lastSelectedDate
        
        return objectsFromAllProviders(predicate: predicate)
    }
    
    static func recentlySelectedObjects() -> [POI] {
        let sortPredicate = Sort.lastSelected()
        return SpatialDataCache.lastSelectedObjects().sorted(by: sortPredicate, maxLength: 5)
    }
    
    @MainActor
    static func fetchEstimatedCoordinate(address: String, in region: CLRegion? = nil, completionHandler: @escaping (GeocodedAddress?) -> Void) {
        guard let geocoder = geocoder else {
            RealmBackendSupportRuntime.logSpatialDataError("Geocode Coordinate Error - Geocoder has not been initialized")
            
            completionHandler(nil)
            return
        }
        
        geocoder.geocodeAddressString(address: address, in: region) { (results) in
            guard let results = results  else {
                RealmBackendSupportRuntime.logSpatialDataError("Geocode Coordinate Error - No results returned")
                SpatialDataCacheRuntime.didMissGeocodeCoordinateResults()
                completionHandler(nil)
                return
            }
            
            completionHandler(results.first)
        }
    }
    
    @MainActor
    static func fetchEstimatedAddress(location: CLLocation, completionHandler: @escaping (GeocodedAddress?) -> Void) {
        guard let geocoder = geocoder else {
            RealmBackendSupportRuntime.logSpatialDataError("Geocode Address Error - Geocoder has not been initialized")
            
            completionHandler(nil)
            return
        }
        
        geocoder.geocodeLocation(location: location) { (results) in
            guard let results = results  else {
                RealmBackendSupportRuntime.logSpatialDataError("Geocode Address Error - No results returned")
                
                completionHandler(nil)
                return
            }
            
            completionHandler(results.first)
        }
    }
    
}
