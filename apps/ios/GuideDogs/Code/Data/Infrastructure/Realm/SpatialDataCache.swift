//
//  SpatialDataCache.swift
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

@MainActor
public enum SpatialDataCacheRuntime {
    public enum TileFetchStatus: Int {
        case missing
        case stale
        case current
    }

    struct Integration {
        var didMissGeocodeCoordinateResults: () -> Void
        var configureDefaults: @MainActor () -> Void
        var roadByKey: @MainActor (String?) -> Road?
        var roadsForIntersectionKey: @MainActor (String) -> [Road]
        var roadCoordinatesForKey: @MainActor (String) -> [CLLocationCoordinate2D]?
        var roadIsRoundaboutForKey: @MainActor (String) -> Bool
        var roadTypeForKey: @MainActor (String) -> String?
        var poiByKey: @MainActor (String?) -> POI?
        var intersectionsForRoadKey: @MainActor (String) -> [SoundscapeIOSData.Intersection]
        var intersectionByKey: @MainActor (String?) -> SoundscapeIOSData.Intersection?
        var fetchEstimatedAddress: @MainActor (CLLocation, @escaping (SSDataContracts.EstimatedAddressReadData?) -> Void) -> Void
        var referenceEntityByID: @MainActor (String) -> ReferenceEntity?
        var tileFetchStatus: @MainActor (VectorTile) throws -> TileFetchStatus
        var replaceTile: @MainActor (VectorTile, TileData) throws -> Void
        var extendTileExpiration: @MainActor (VectorTile) throws -> Void
        var expireAllTiles: @MainActor () throws -> Void

        static func backendDefaults(
            didMissGeocodeCoordinateResults: @escaping () -> Void = {
                SpatialDataCacheRuntime.debugAssertUnconfigured(#function)
            }
        ) -> Self {
            let mirror = GRDBSpatialCacheMaintenanceService()
            return Self(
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

                    return mirror.resolvedRoad(byKey: key)
                },
                roadsForIntersectionKey: { key in
                    mirror.resolvedRoads(forIntersectionKey: key)
                },
                roadCoordinatesForKey: { key in
                    mirror.resolvedRoadCoordinates(forKey: key)
                },
                roadIsRoundaboutForKey: { key in
                    mirror.resolvedRoadIsRoundabout(forKey: key)
                },
                roadTypeForKey: { key in
                    mirror.resolvedRoadType(forKey: key)
                },
                poiByKey: { key in
                    guard let key else {
                        return nil
                    }

                    return mirror.resolvedPointOfInterest(byKey: key)
                },
                intersectionsForRoadKey: { key in
                    mirror.resolvedIntersections(forRoadKey: key)
                },
                intersectionByKey: { key in
                    guard let key else {
                        return nil
                    }

                    return mirror.resolvedIntersection(byKey: key)
                },
                fetchEstimatedAddress: { location, completion in
                    SpatialDataCache.fetchEstimatedAddress(location: location) { address in
                        completion(address?.estimatedAddressReadData)
                    }
                },
                referenceEntityByID: { id in
                    if let reference = SpatialDataCacheDirectUserStore.referenceEntity(byID: id) {
                        return reference
                    }

                    return SpatialDataCache.referenceEntityByKey(id)?.domainEntity
                },
                tileFetchStatus: { tile in
                    switch try mirror.tileFetchStatus(for: tile) {
                    case .missing:
                        .missing
                    case .stale:
                        .stale
                    case .current:
                        .current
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

    static func configureDefaults() {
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

    public static func roads(forIntersectionKey key: String) -> [Road] {
        integration.roadsForIntersectionKey(key)
    }

    public static func roadCoordinates(forKey key: String) -> [CLLocationCoordinate2D]? {
        integration.roadCoordinatesForKey(key)
    }

    public static func roadIsRoundabout(forKey key: String) -> Bool {
        integration.roadIsRoundaboutForKey(key)
    }

    public static func roadType(forKey key: String) -> String? {
        integration.roadTypeForKey(key)
    }

    public static func poi(by key: String?) -> POI? {
        integration.poiByKey(key)
    }

    public static func intersections(forRoadKey key: String) -> [SoundscapeIOSData.Intersection] {
        integration.intersectionsForRoadKey(key)
    }

    public static func intersection(by key: String?) -> SoundscapeIOSData.Intersection? {
        integration.intersectionByKey(key)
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

    public static func fetchEstimatedAddress(for location: CLLocation, completion: @escaping (SSDataContracts.EstimatedAddressReadData?) -> Void) {
        integration.fetchEstimatedAddress(location, completion)
    }

    public static func referenceEntity(byID id: String) -> ReferenceEntity? {
        integration.referenceEntityByID(id)
    }

    public static func tileFetchStatus(for tile: VectorTile) throws -> TileFetchStatus {
        try integration.tileFetchStatus(tile)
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
        if let storeReferences = SpatialDataCacheDirectUserStore.referenceEntities(
            near: coordinate,
            range: range
        ) {
            let fallbackReferences = SpatialDataCache.referenceEntitiesNear(coordinate, range: range).map(\.domainEntity)
            return SpatialDataCacheDirectUserStore.mergedReferences(preferred: storeReferences, fallback: fallbackReferences)
        }

        return SpatialDataCache.referenceEntitiesNear(coordinate, range: range).map(\.domainEntity)
    }

    public static func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity] {
        referenceEntities(near: coordinate, range: range)
    }

    static func genericLocationsNearby(_ location: CLLocation, range: CLLocationDistance?) -> [POI] {
        if let storeLocations = SpatialDataCacheDirectUserStore.genericLocations(near: location, range: range) {
            let fallbackLocations = SpatialDataCache
                .referenceEntitiesNear(location.coordinate, range: range ?? SpatialDataDefaults.cacheDistance)
                .filter { !$0.isTemp && $0.entityKey == nil }
                .map { $0.getPOI() }
            return SpatialDataCacheDirectUserStore.mergedPOIs(preferred: storeLocations, fallback: fallbackLocations)
        }

        return SpatialDataCache
            .referenceEntitiesNear(location.coordinate, range: range ?? SpatialDataDefaults.cacheDistance)
            .filter { !$0.isTemp && $0.entityKey == nil }
            .map { $0.getPOI() }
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

    nonisolated public static func cachedTileETag(for tile: VectorTile) throws -> String {
        try SpatialDataCache.cachedTileETag(for: tile)
    }

    nonisolated private static func debugAssertUnconfigured(_ method: StaticString) {
#if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            assertionFailure("SpatialDataCacheRuntime is unconfigured when calling \(method)")
        }
#endif
    }
}

@MainActor
public enum RealmSpatialGraphResolver {
    public static func pointOfInterest(byKey key: String?) -> POI? {
        guard let key else {
            return nil
        }

        return GRDBSpatialCacheMaintenanceService().resolvedPointOfInterest(byKey: key)
    }

    public static func intersections(forRoadKey key: String) -> [SoundscapeIOSData.Intersection] {
        GRDBSpatialCacheMaintenanceService().resolvedIntersections(forRoadKey: key)
    }

    public static func roads(forIntersectionKey key: String) -> [Road] {
        GRDBSpatialCacheMaintenanceService().resolvedRoads(forIntersectionKey: key)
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

public struct RealmSpatialCacheMaintenanceService: SpatialCacheMaintenanceService {
    public init() {}

    @MainActor
    public func clearCacheFiles() -> Bool {
        SpatialDataCache.clearCacheFiles()
    }

    @MainActor
    public func tileFetchStatus(for tile: VectorTile) throws -> SpatialCacheTileFetchStatus {
        switch try SpatialDataCache.tileFetchStatus(for: tile) {
        case .missing:
            .missing
        case .stale:
            .stale
        case .current:
            .current
        }
    }

    @MainActor
    public func storeFetchedTile(
        _ tile: VectorTile,
        parsedData json: [String: Any],
        etag: String,
        superCategories: SuperCategories
    ) throws {
        try SpatialDataCache.storeFetchedTile(
            tile,
            parsedData: json,
            etag: etag,
            superCategories: superCategories
        )
    }

    @MainActor
    public func trackedTiles(at zoomLevel: UInt,
                             destinationCoordinate: CLLocationCoordinate2D? = nil) -> Set<VectorTile> {
        SpatialDataCache.trackedTiles(at: zoomLevel, destinationCoordinate: destinationCoordinate)
    }

    @MainActor
    public func refreshCachedTile(_ tile: VectorTile) throws {
        try SpatialDataCache.refreshCachedTile(tile)
    }

    @MainActor
    public func expireCachedTiles() throws {
        try SpatialDataCache.expireCachedTiles()
    }

    public func cachedTileETag(for tile: VectorTile) throws -> String {
        try SpatialDataCache.cachedTileETag(for: tile)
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
        if let reference = SpatialDataCacheDirectUserStore.referenceEntity(byID: key),
           reference.entityKey == nil {
            return GenericLocation(ref: reference)
        }

        return SpatialDataCache.referenceEntityByKey(key)?.getPOI()
    }

    func objects(predicate: NSPredicate) -> [POI] {
        if predicate.predicateFormat.contains("lastSelectedDate"),
           let recentGenericLocations = SpatialDataCacheDirectUserStore.recentlySelectedGenericLocations() {
            return recentGenericLocations
        }

        return SpatialDataCache
            .referenceEntities(
                with: NSCompoundPredicate(andPredicateWithSubpredicates: [
                    NSPredicate(format: "entityKey == nil AND isTemp == false"),
                    predicate,
                ])
            )
            .map { $0.getPOI() }
    }
}

@MainActor
private enum SpatialDataCacheDirectUserStore {
    static func load() -> GRDBUserDataStore? {
        try? GRDBUserDataStore()
    }

    static func referenceEntity(byID id: String) -> ReferenceEntity? {
        guard let store = load() else {
            return nil
        }

        return try? store.referenceEntity(byID: id)
    }

    static func referenceEntities(near coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity]? {
        guard let store = load() else {
            return nil
        }

        return try? store.referenceEntities(
            near: coordinate.ssGeoCoordinate,
            rangeMeters: range,
            isTemp: false
        )
    }

    static func genericLocations(near location: CLLocation, range: CLLocationDistance?) -> [POI]? {
        guard let store = load() else {
            return nil
        }

        return try? store.genericLocations(
            near: location.ssGeoLocation,
            rangeMeters: range
        )
    }

    static func referenceEntity(byGenericLocation location: GenericLocation) -> ReferenceEntity? {
        guard let store = load() else {
            return nil
        }

        return try? store.referenceEntity(byGenericLocation: location)
    }

    static func recentlySelectedGenericLocations() -> [POI]? {
        guard let store = load(),
              let references = try? store.referenceEntities() else {
            return nil
        }

        return references
            .filter { !$0.isTemp && $0.entityKey == nil && $0.lastSelectedDate != nil }
            .sorted { ($0.lastSelectedDate ?? .distantPast) > ($1.lastSelectedDate ?? .distantPast) }
            .map(GenericLocation.init(ref:))
    }

    static func mergedReferences(preferred: [ReferenceEntity], fallback: [ReferenceEntity]) -> [ReferenceEntity] {
        var referencesByID: [String: ReferenceEntity] = [:]
        referencesByID.reserveCapacity(preferred.count + fallback.count)

        for reference in fallback {
            referencesByID[reference.id] = reference
        }

        for reference in preferred {
            referencesByID[reference.id] = reference
        }

        return Array(referencesByID.values)
    }

    static func mergedPOIs(preferred: [POI], fallback: [POI]) -> [POI] {
        var pointsOfInterestByKey: [String: POI] = [:]
        pointsOfInterestByKey.reserveCapacity(preferred.count + fallback.count)

        for pointOfInterest in fallback {
            pointsOfInterestByKey[pointOfInterest.key] = pointOfInterest
        }

        for pointOfInterest in preferred {
            pointsOfInterestByKey[pointOfInterest.key] = pointOfInterest
        }

        return Array(pointsOfInterestByKey.values)
    }
}

@MainActor
extension OSMPOISearchProvider {
    func search(byKey key: String) -> POI? {
        GRDBSpatialCacheMaintenanceService().resolvedPointOfInterest(byKey: key)
    }

    func objects(predicate: NSPredicate) -> [POI] {
        GRDBSpatialCacheMaintenanceService()
            .resolvedCachedPointOfInterestEntities(matching: predicate)
            .map { $0 as any POI }
    }
}

@MainActor
extension AddressSearchProvider {
    func search(byKey key: String) -> POI? {
        GRDBSpatialCacheMaintenanceService().resolvedAddress(byKey: key)
    }

    func objects(predicate: NSPredicate) -> [POI] {
        GRDBSpatialCacheMaintenanceService()
            .resolvedCachedAddresses(matching: predicate)
            .map { $0 as any POI }
    }
}

private enum SpatialDataCacheRealmFallback {
    static func cachedAddress(byKey key: String) -> Address? {
        autoreleasepool {
            guard let cache = try? RealmHelper.getCacheRealm() else {
                RealmBackendSupportRuntime.logSpatialDataError("Address Search by Key Error - Cannot get cache Realm")
                return nil
            }

            return cache.object(ofType: Address.self, forPrimaryKey: key)
        }
    }

    static func cachedAddresses(matching predicate: NSPredicate) -> [Address] {
        autoreleasepool {
            guard let cache = try? RealmHelper.getCacheRealm() else {
                RealmBackendSupportRuntime.logSpatialDataError("Address Object Search Error - Cannot get cache Realm")
                return []
            }

            return Array(cache.objects(Address.self).filter(predicate))
        }
    }

    static func allTileData() -> [TileData] {
        do {
            let cache = try RealmHelper.getCacheRealm()
            return Array(cache.objects(TileData.self))
        } catch {
            return []
        }
    }

    static func allCachedAddresses() -> [Address] {
        autoreleasepool {
            guard let cache = try? RealmHelper.getCacheRealm() else {
                RealmBackendSupportRuntime.logSpatialDataError("Address Object Search Error - Cannot get cache Realm")
                return []
            }

            return Array(cache.objects(Address.self))
        }
    }

}

@MainActor
class SpatialDataCache: NSObject {
    enum TileFetchStatus: Int {
        case missing
        case stale
        case current
    }
    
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
    
    static func resolvedAddress(
        byKey key: String,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService(),
        fallbackAddressesLookup: () -> [Address] = SpatialDataCacheRealmFallback.allCachedAddresses
    ) -> Address? {
        let mirroredAddress = try? mirror.mirroredAddress(byKey: key)
        if let address = mirroredAddress.flatMap({ $0 }) {
            return address
        }

        backfillAllFallbackCachedAddressesToMirrorIfNeeded(using: mirror,
                                                          fallbackAddressesLookup: fallbackAddressesLookup)
        return (try? mirror.mirroredAddress(byKey: key)).flatMap { $0 }
    }

    static func persistPointOfInterestSelectionDate(
        forKey key: String,
        to date: Date = Date(),
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService(),
        fallbackTileDataLookup: () -> [TileData] = SpatialDataCacheRealmFallback.allTileData
    ) throws -> POI? {
        if (try? mirror.mirroredPointOfInterest(byKey: key)) == nil {
            backfillAllFallbackTileDataToMirrorIfNeeded(using: mirror, fallbackTileDataLookup: fallbackTileDataLookup)
        }

        do {
            try mirror.storePointOfInterestSelectionDate(date, forKey: key)
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to mirror POI selection metadata into GRDB: \(error)")
        }

        return resolvedPointOfInterest(byKey: key, using: mirror)
    }

    static func resolvedCachedAddresses(
        matching predicate: NSPredicate,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService(),
        fallbackAddressesLookup: () -> [Address] = SpatialDataCacheRealmFallback.allCachedAddresses
    ) -> [Address] {
        let mirroredAddresses = (try? mirror.mirroredAddresses(matching: predicate)) ?? []
        if !mirroredAddresses.isEmpty {
            return mirroredAddresses
        }

        backfillAllFallbackCachedAddressesToMirrorIfNeeded(using: mirror,
                                                          fallbackAddressesLookup: fallbackAddressesLookup)
        return (try? mirror.mirroredAddresses(matching: predicate)) ?? []
    }

    static func resolvedCachedAddressRecords(
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService(),
        fallbackAddressesLookup: () -> [Address] = SpatialDataCacheRealmFallback.allCachedAddresses
    ) -> [AddressCacheRecord] {
        let mirroredRecords = (try? mirror.mirroredCachedAddressRecords()) ?? []
        if !mirroredRecords.isEmpty {
            return mirroredRecords
        }

        backfillAllFallbackCachedAddressesToMirrorIfNeeded(using: mirror,
                                                          fallbackAddressesLookup: fallbackAddressesLookup)
        return (try? mirror.mirroredCachedAddressRecords()) ?? []
    }

    static func resolvedCachedPointOfInterestEntities(
        matching predicate: NSPredicate,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService(),
        fallbackTileDataLookup: () -> [TileData] = SpatialDataCacheRealmFallback.allTileData
    ) -> [GDASpatialDataResultEntity] {
        let mirroredEntities = (try? mirror.mirroredEntities(matching: predicate)) ?? []
        if !mirroredEntities.isEmpty {
            return mirroredEntities
        }
        backfillAllFallbackTileDataToMirrorIfNeeded(using: mirror, fallbackTileDataLookup: fallbackTileDataLookup)
        return (try? mirror.mirroredEntities(matching: predicate)) ?? []
    }

    private static func rawSearchByKey(key: String) -> POI? {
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

    static func searchByKey(key: String) -> POI? {
        resolvedPointOfInterest(byKey: key)
    }

    static func resolvedPointOfInterest(
        byKey key: String,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()
    ) -> POI? {
        let mirroredPointOfInterest = try? mirror.mirroredPointOfInterest(byKey: key)
        if let pointOfInterest = mirroredPointOfInterest.flatMap({ $0 }) {
            return pointOfInterest
        }

        return rawSearchByKey(key: key)
    }

    static func resolvedFallbackPointOfInterest(
        byKey key: String,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService(),
        fallbackTileDataLookup: () -> [TileData] = SpatialDataCacheRealmFallback.allTileData
    ) -> GDASpatialDataResultEntity? {
        if let mirroredPointOfInterest = try? mirror.mirroredPointOfInterest(byKey: key),
           let mirroredEntity = mirroredPointOfInterest as? GDASpatialDataResultEntity {
            return mirroredEntity
        }

        backfillAllFallbackTileDataToMirrorIfNeeded(using: mirror, fallbackTileDataLookup: fallbackTileDataLookup)

        if let mirroredPointOfInterest = try? mirror.mirroredPointOfInterest(byKey: key),
           let mirroredEntity = mirroredPointOfInterest as? GDASpatialDataResultEntity {
            return mirroredEntity
        }

        return nil
    }

    // MARK: Road Entities

    static func road(withKey key: String) -> Road? {
        resolvedRoad(byKey: key)
    }

    static func resolvedRoad(
        byKey key: String,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()
    ) -> Road? {
        let mirroredRoad = try? mirror.mirroredRoad(byKey: key)
        if let road = mirroredRoad.flatMap({ $0 }) {
            return road
        }

        return fallbackRoadEntity(byKey: key, using: mirror)
    }

    static func resolvedRoadCoordinates(
        forKey key: String,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()
    ) -> [CLLocationCoordinate2D]? {
        let mirroredRoad = try? mirror.mirroredRoad(byKey: key)
        if let road = mirroredRoad.flatMap({ $0 }) {
            return road.roadCoordinates
        }

        guard let road = fallbackRoadEntity(byKey: key, using: mirror),
              let points = road.coordinates as? SSDataContracts.GALine else {
            return nil
        }

        return points.map { CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) }
    }

    static func resolvedRoadIsRoundabout(
        forKey key: String,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()
    ) -> Bool {
        let mirroredRoad = try? mirror.mirroredRoad(byKey: key)
        if let road = mirroredRoad.flatMap({ $0 }) {
            return road.isRoundabout
        }

        return fallbackRoadEntity(byKey: key, using: mirror)?.roundabout ?? false
    }

    static func resolvedRoadType(
        forKey key: String,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()
    ) -> String? {
        let mirroredRoad = try? mirror.mirroredRoad(byKey: key)
        if let road = mirroredRoad.flatMap({ $0 }) {
            return road.roadType
        }

        return fallbackRoadEntity(byKey: key, using: mirror)?.nameTag ?? "road"
    }

    static func roads(withPredicate predicate: NSPredicate) -> [Road]? {
        resolvedCachedPointOfInterestEntities(matching: predicate).map { $0 as any Road }
    }

    static func resolvedRoads(
        forIntersectionKey key: String,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()
    ) -> [Road] {
        if let roads = try? mirror.mirroredRoads(forIntersectionKey: key),
           !roads.isEmpty {
            return roads
        }

        let fallbackTileData = backfillAllFallbackTileDataToMirrorIfNeeded(using: mirror)

        if let mirroredRoads = try? mirror.mirroredRoads(forIntersectionKey: key),
           !mirroredRoads.isEmpty {
            return mirroredRoads
        }

        guard let intersection = fallbackTileData
            .flatMap(\.intersectionEntities)
            .first(where: { $0.key == key }) ?? resolvedIntersectionEntity(byKey: key, using: mirror) else {
            return []
        }

        let fallbackRoadsByKey = Dictionary(uniqueKeysWithValues: fallbackTileData
            .flatMap(\.roadEntities)
            .map { ($0.key, $0 as any Road) })

        return intersection.roadKeys.compactMap { fallbackRoadsByKey[$0] ?? fallbackRoadEntity(byKey: $0, using: mirror) }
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
        resolvedIntersectionEntity(byKey: key)
    }

    static func resolvedIntersectionEntity(
        byKey key: String,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()
    ) -> Intersection? {
        if let intersection = (try? mirror.mirroredIntersectionEntity(byKey: key)).flatMap({ $0 }) {
            return intersection
        }

        let fallbackTileData = backfillAllFallbackTileDataToMirrorIfNeeded(using: mirror)

        if let intersection = (try? mirror.mirroredIntersectionEntity(byKey: key)).flatMap({ $0 }) {
            return intersection
        }

        return fallbackTileData
            .flatMap(\.intersectionEntities)
            .first(where: { $0.key == key })
    }

    static func resolvedIntersection(
        byKey key: String,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()
    ) -> SoundscapeIOSData.Intersection? {
        resolvedIntersectionEntity(byKey: key, using: mirror)?.readModel
    }
    
    static func intersections(forRoadKey roadKey: String) -> [Intersection]? {
        resolvedIntersectionEntities(forRoadKey: roadKey)
    }

    static func resolvedIntersectionEntities(
        forRoadKey roadKey: String,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()
    ) -> [Intersection] {
        if let intersections = try? mirror.mirroredIntersectionEntities(forRoadKey: roadKey),
           !intersections.isEmpty {
            return intersections
        }

        let fallbackTileData = backfillAllFallbackTileDataToMirrorIfNeeded(using: mirror)

        if let mirroredIntersections = try? mirror.mirroredIntersectionEntities(forRoadKey: roadKey),
           !mirroredIntersections.isEmpty {
            return mirroredIntersections
        }

        let fallbackIntersections = fallbackTileData
            .flatMap(\.intersectionEntities)
            .filter { $0.roadKeys.contains(roadKey) }
        if !fallbackIntersections.isEmpty {
            return fallbackIntersections
        }

        return []
    }

    static func resolvedIntersections(
        forRoadKey roadKey: String,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()
    ) -> [SoundscapeIOSData.Intersection] {
        resolvedIntersectionEntities(forRoadKey: roadKey, using: mirror).map(\.readModel)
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

    static func clearCacheFiles() -> Bool {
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

    static func storeFetchedTile(_ tile: VectorTile,
                                 parsedData json: [String: Any],
                                 etag: String,
                                 superCategories: SuperCategories) throws {
        let data = TileData.make(withParsedData: json,
                                 quadkey: tile.quadKey,
                                 etag: etag,
                                 superCategories: superCategories)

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
    }

    static func tileFetchStatus(for tile: VectorTile) throws -> TileFetchStatus {
        try resolvedTileFetchStatus(for: tile)
    }

    static func resolvedTileFetchStatus(
        for tile: VectorTile,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService(),
        fallbackTileDataLookup: () -> [TileData] = SpatialDataCacheRealmFallback.allTileData
    ) throws -> TileFetchStatus {
        if let fetchStatus = try mirror.mirroredTileFetchStatus(for: tile) {
            return fetchStatus
        }

        let fallbackTileData = backfillAllFallbackTileDataToMirrorIfNeeded(using: mirror,
                                                                           fallbackTileDataLookup: fallbackTileDataLookup)

        if let mirroredFetchStatus = try mirror.mirroredTileFetchStatus(for: tile) {
            return mirroredFetchStatus
        }

        guard let fallbackTile = fallbackTileData.first(where: { $0.tile.quadKey == tile.quadKey }) else {
            return .missing
        }

        return fallbackTile.isExpired() ? .stale : .current
    }

    static func refreshCachedTile(_ tile: VectorTile) throws {
        try autoreleasepool {
            let cache = try RealmHelper.getCacheRealm()

            guard let existingTile = cache.object(ofType: TileData.self, forPrimaryKey: tile.quadKey) else {
                return
            }

            try cache.write {
                existingTile.refreshExpiration()
            }
        }
    }

    static func expireCachedTiles() throws {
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

    static func trackedTiles(at zoomLevel: UInt,
                             destinationCoordinate: CLLocationCoordinate2D? = nil) -> Set<VectorTile> {
        tiles(forDestinations: true,
              forReferences: true,
              at: zoomLevel,
              destinationCoordinate: destinationCoordinate)
    }
    
    private static func snapshot(from tileData: TileData) -> SpatialDataTileSnapshot {
        SpatialDataTileSnapshot(
            tile: tileData.tile,
            pointsOfInterest: tileData.pointOfInterestEntities,
            intersections: tileData.intersectionEntities.map(\.readModel),
            roads: tileData.roadEntities
        )
    }

    static func resolvedTileData(
        for tiles: [VectorTile],
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService(),
        fallbackTileDataLookup: () -> [TileData] = SpatialDataCacheRealmFallback.allTileData
    ) -> [TileData] {
        guard !tiles.isEmpty else {
            return []
        }

        let mirroredTileDataByQuadKey = (try? mirror.mirroredTileDataByQuadKey(for: tiles)) ?? [:]
        let missingTiles = tiles.filter { mirroredTileDataByQuadKey[$0.quadKey] == nil }
        let fallbackTileData = missingTiles.isEmpty
            ? []
            : backfillAllFallbackTileDataToMirrorIfNeeded(using: mirror,
                                                          fallbackTileDataLookup: fallbackTileDataLookup)
        let backfilledTileDataByQuadKey = (try? mirror.mirroredTileDataByQuadKey(for: missingTiles)) ?? [:]
        let missingQuadKeys = Set(missingTiles.map(\.quadKey))
        let fallbackTileDataByQuadKey = Dictionary(uniqueKeysWithValues: fallbackTileData
            .filter { missingQuadKeys.contains($0.tile.quadKey) }
            .map { tileData in
            (tileData.tile.quadKey, tileData)
        })

        return tiles.compactMap { tile in
            mirroredTileDataByQuadKey[tile.quadKey]
                ?? backfilledTileDataByQuadKey[tile.quadKey]
                ?? fallbackTileDataByQuadKey[tile.quadKey]
        }
    }

    static func resolvedTileSnapshots(
        for tiles: [VectorTile],
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService()
    ) -> [SpatialDataTileSnapshot] {
        resolvedTileData(for: tiles, using: mirror).map(snapshot)
    }

    static func tileData(for tiles: [VectorTile]) -> [TileData] {
        resolvedTileData(for: tiles)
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

    nonisolated static func cachedTileETag(for tile: VectorTile) throws -> String {
        try resolvedCachedTileETag(for: tile)
    }

    nonisolated static func resolvedCachedTileETag(
        for tile: VectorTile,
        using mirror: GRDBSpatialCacheMaintenanceService = GRDBSpatialCacheMaintenanceService(),
        fallbackTileDataLookup: () -> [TileData] = SpatialDataCacheRealmFallback.allTileData
    ) throws -> String {
        if let etag = try mirror.mirroredCachedTileETag(for: tile) {
            return etag
        }

        let fallbackTileData = backfillAllFallbackTileDataToMirrorIfNeeded(using: mirror,
                                                                           fallbackTileDataLookup: fallbackTileDataLookup)

        if let mirroredETag = try mirror.mirroredCachedTileETag(for: tile) {
            return mirroredETag
        }

        return fallbackTileData.first(where: { $0.tile.quadKey == tile.quadKey })?.etag ?? ""
    }

    private static func fallbackRoadEntity(
        byKey key: String,
        using mirror: GRDBSpatialCacheMaintenanceService
    ) -> GDASpatialDataResultEntity? {
        let fallbackTileData = backfillAllFallbackTileDataToMirrorIfNeeded(using: mirror)

        if let road = (try? mirror.mirroredRoad(byKey: key)).flatMap({ $0 }) as? GDASpatialDataResultEntity {
            return road
        }

        return fallbackTileData
            .flatMap(\.roadEntities)
            .first(where: { $0.key == key })
    }

    private static func backfillCachedAddressesToMirror(
        _ addresses: [Address],
        using mirror: GRDBSpatialCacheMaintenanceService
    ) {
        guard !addresses.isEmpty else {
            return
        }

        do {
            try mirror.storeCachedAddresses(addresses.map(cachedAddressRecord(from:)))
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to mirror fallback cached addresses into GRDB: \(error)")
        }
    }

    @discardableResult
    private static func backfillAllFallbackCachedAddressesToMirrorIfNeeded(
        using mirror: GRDBSpatialCacheMaintenanceService,
        fallbackAddressesLookup: () -> [Address] = SpatialDataCacheRealmFallback.allCachedAddresses
    ) -> [Address] {
        if (try? mirror.hasSeededLegacyCachedAddresses()) == true {
            return []
        }

        let fallbackAddresses = fallbackAddressesLookup()
        backfillCachedAddressesToMirror(fallbackAddresses, using: mirror)

        do {
            try mirror.markLegacyCachedAddressesSeeded()
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to persist GRDB legacy cached-address seed state: \(error)")
        }

        return fallbackAddresses
    }

    @discardableResult
    nonisolated private static func backfillAllFallbackTileDataToMirrorIfNeeded(
        using mirror: GRDBSpatialCacheMaintenanceService,
        fallbackTileDataLookup: () -> [TileData] = SpatialDataCacheRealmFallback.allTileData
    ) -> [TileData] {
        if (try? mirror.hasSeededLegacyFallbackTileData()) == true {
            return []
        }

        let fallbackTileData = fallbackTileDataLookup()
        backfillTileDataToMirror(fallbackTileData, using: mirror)

        do {
            try mirror.markLegacyFallbackTileDataSeeded()
        } catch {
            RealmBackendSupportRuntime.logAppError("Unable to persist GRDB legacy fallback seed state: \(error)")
        }

        return fallbackTileData
    }

    nonisolated private static func backfillTileDataToMirror(
        _ tileData: [TileData],
        using mirror: GRDBSpatialCacheMaintenanceService
    ) {
        guard !tileData.isEmpty else {
            return
        }

        for tile in tileData {
            do {
                try mirror.storeLegacyTileData(tile)
            } catch {
                RealmBackendSupportRuntime.logAppError("Unable to mirror fallback cached tile \(tile.tile.quadKey) into GRDB: \(error)")
            }
        }
    }

    private static func cachedAddressRecord(from address: Address) -> AddressCacheRecord {
        AddressCacheRecord(
            key: address.key,
            lastSelectedDate: address.lastSelectedDate,
            name: address.name,
            estimatedAddress: EstimatedAddressReadData(
                addressLine: address.addressLine,
                streetName: address.streetName,
                subThoroughfare: nil
            ),
            coordinate: SSGeoCoordinate(latitude: address.latitude, longitude: address.longitude),
            centroidCoordinate: SSGeoCoordinate(
                latitude: address.centroidLatitude,
                longitude: address.centroidLongitude
            ),
            searchString: address.searchString
        )
    }

}
