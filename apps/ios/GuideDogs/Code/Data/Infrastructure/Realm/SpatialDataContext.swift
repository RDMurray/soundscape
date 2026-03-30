//
//  SpatialDataContext.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation
import SSGeo
import SoundscapeIOSData
import struct SSDataDomain.ReferenceEntity

enum SpatialDataState {
    case error
    case loadingCategories
    case waitingForLocation
    case loading
    case ready
}

enum SpatialDataContextError: Error {
    case noCategories
    case missingData
}

enum SpatialDataContextDefaults {
    static let zoomLevel: UInt = 16
    static let cacheDistance: CLLocationDistance = 1000
    static let initialPOISearchDistance: CLLocationDistance = 200
    static let expansionPOISearchDistance: CLLocationDistance = 200
    static let refreshTimeInterval: TimeInterval = 5.0
    static let refreshDistanceInterval: CLLocationDistance = 5.0
}

@MainActor
enum SpatialDataContextRuntime {
    static func currentUserLocation() -> CLLocation? {
        DataRuntimeProviderRegistry.providers.spatialDataContextCurrentUserLocation()
    }

    static func performInitialCloudSync(_ completion: @escaping () -> Void) {
        DataRuntimeProviderRegistry.providers.spatialDataContextPerformInitialCloudSync(completion)
    }

    static func clearCalloutHistory() {
        DataRuntimeProviderRegistry.providers.spatialDataContextClearCalloutHistory()
    }

    static func isApplicationInNormalState() -> Bool {
        DataRuntimeProviderRegistry.providers.spatialDataContextIsApplicationInNormalState()
    }

    static func updateAudioEngineUserLocation(_ location: CLLocation) {
        DataRuntimeProviderRegistry.providers.spatialDataContextUpdateAudioEngineUserLocation(location)
    }

    static func processEvent(_ event: Event) {
        DataRuntimeProviderRegistry.providers.spatialDataContextProcessEvent(event)
    }
}

extension Notification.Name {
    static let spatialDataStateChanged = Notification.Name("GDASpatialDataStateChanged")
    static let tilesDidUpdate = Notification.Name("TilesDidUpdate")
    static let locationUpdated = Notification.Name("GDALocationUpdated")
}

// MARK: -

@MainActor
class SpatialDataContext: NSObject, SpatialDataProtocol {
    
    // MARK: Constants
    
    struct Keys {
        static let state = "GDAGeolocationState"
        static let location = "GDAGeolocation"
        static let categoriesVersion = "GDACategoriesVersion"
    }
    
    // MARK: - Properties

    nonisolated(unsafe) static var zoomLevel: UInt { SpatialDataContextDefaults.zoomLevel }
    nonisolated(unsafe) static var cacheDistance: CLLocationDistance { SpatialDataContextDefaults.cacheDistance }
    nonisolated(unsafe) static var initialPOISearchDistance: CLLocationDistance { SpatialDataContextDefaults.initialPOISearchDistance }
    nonisolated(unsafe) static var expansionPOISearchDistance: CLLocationDistance { SpatialDataContextDefaults.expansionPOISearchDistance }
    nonisolated(unsafe) static var refreshTimeInterval: TimeInterval { SpatialDataContextDefaults.refreshTimeInterval }
    nonisolated(unsafe) static var refreshDistanceInterval: CLLocationDistance { SpatialDataContextDefaults.refreshDistanceInterval }

    private(set) weak var geolocationManager: GeolocationManagerProtocol?
    private(set) var motionActivityContext: MotionActivityProtocol

    private weak var deviceContext: UIDeviceManager!
    private let serviceModel: OSMServiceModelProtocol
    
    let destinationManager: DestinationManagerProtocol
    
    private weak var settings: SettingsContext?

    fileprivate var updateFilter: MotionActivityUpdateFilter
    fileprivate var superCategories: SuperCategories?
    
    fileprivate var currentLocation: CLLocation?
    fileprivate var originalRequestLocation: CLLocation?

    fileprivate var prioritize = false
    private var expectedTilesCount = 0
    private var canceledTilesCount = 0
    private var toFetch: [VectorTile] = []
    
    // MARK: Synchronized Properties
    
    private let networkQueue = DispatchQueue(label: "services.soundscape.spatialdata.network", qos: .utility)
    private var fetchingTiles = false
    
    /// Set of tiles the spatial data context is currently using to generate the list of spatial data result entities around the user
    private var tiles: Set<VectorTile> = []
    private var tileSnapshotCacheByTile: [VectorTile: SpatialDataTileSnapshot] = [:]
    private var referenceEntityCache: [ReferenceEntity] = []
    private var genericLocationCache: [POI] = []
    private var locationUpdateRevision = 0
    
    // MARK: Error Recovery Properties
    
    private let errorRecoveryDelay = 60.0
    private var errorRecoveryTask: Task<Void, Never>?
    
    // MARK: Observed Properties
    
    private(set) var state = SpatialDataState.loadingCategories {
        didSet {
            guard oldValue != state else {
                return
            }
            
            if state == .error {
                scheduleErrorRecovery()
            }
            
            NotificationCenter.default.post(name: Notification.Name.spatialDataStateChanged, object: self, userInfo: [SpatialDataContext.Keys.state: self.state])
        }
    }
    
    // MARK: Computed Properties
    
    private var currentTile: VectorTile? {
        guard let location = currentLocation else {
            return nil
        }
        
        return VectorTile.tileForLocation(location, zoom: Self.zoomLevel)
    }

    private var activeDestinationPOI: POI? {
        destinationManager.currentDestinationPOI
    }
    
    var loadedSpatialData: Bool {
        !fetchingTiles && superCategories != nil && !tiles.isEmpty
    }
    
    var currentTiles: [VectorTile] {
        // Direct snapshot; Set iteration is cheap and confined to main actor
        Array(tiles)
    }
    
    // MARK: - Initialization

    init(geolocation: GeolocationManagerProtocol,
         motionActivity: MotionActivityProtocol,
         services: OSMServiceModelProtocol,
         device: UIDeviceManager,
         destinationManager destinations: DestinationManagerProtocol,
         settings settingsContext: SettingsContext) {
        
        deviceContext = device
        geolocationManager = geolocation
        motionActivityContext = motionActivity

        serviceModel = services
        destinationManager = destinations
        settings = settingsContext
        
        updateFilter = MotionActivityUpdateFilter(minTime: Self.refreshTimeInterval,
                                                  minDistance: Self.refreshDistanceInterval,
                                                  motionActivity: motionActivity)

        super.init()
        
        NotificationCenter.default.addObserver(self, selector: #selector(self.onNetworkConnectionDidChange), name: Notification.Name.networkConnectionChanged, object: nil)
        
        // Parse the super categories from the assets file
        guard let categories = SpatialDataContext.loadDefaultCategories() else {
            GDLogAppError("Unable to load super categories")
            state = .error
            superCategories = [:]
            return
        }
        
        state = .waitingForLocation
        superCategories = categories
        
        // Register to receive a notification when the app has finished initializing
        NotificationCenter.default.addObserver(self, selector: #selector(self.onAppDidInitialize), name: NSNotification.Name.appDidInitialize, object: nil)
        
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(handleCloudKeyValueStoreDidChange),
                                               name: .cloudKeyValueStoreDidChange,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(handleMarkerDataDidChange),
                                               name: .markerAdded,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(handleMarkerDataDidChange),
                                               name: .markerUpdated,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(handleMarkerDataDidChange),
                                               name: .markerRemoved,
                                               object: nil)
    }
    
    @MainActor
    @objc private func onAppDidInitialize() {
        // Run the initial spatial data update
        
        guard let location = SpatialDataContextRuntime.currentUserLocation() else {
            GDLogSpatialDataWarn("SpatialDataContext initialized, but no location data is available yet...")
            return
        }
        
        currentLocation = location
        
        guard updateFilter.shouldUpdate(location: location) else {
            GDLogSpatialDataWarn("SpatialDataContext initialized, but should update returned false...")
            return
        }
        
        state = .loading
        
        // There is no point to try updating if we don't have a network connection
        guard deviceContext.isNetworkConnectionAvailable else {
            let tile = VectorTile.tileForLocation(location, zoom: Self.zoomLevel)
            
            // This is only an error if the current tile isn't cached
            if SpatialDataContext.isCached(tile: tile) {
                state = .ready
            } else {
                state = .error
            }
            
            return
        }
        
        updateSpatialDataAsync(location: location)
    }
    
    @MainActor
    func start() {
        geolocationManager?.updateDelegate = self
        
        motionActivityContext.startActivityUpdates()
        
        if !FirstUseExperience.didComplete(.iCloudBackup) {
            // Getting the `.initialSync` notification from iCloud is not reliable so we force sync
            GDLogCloudInfo("Performing initial cloud sync")
            SpatialDataContextRuntime.performInitialCloudSync {
                FirstUseExperience.setDidComplete(for: .iCloudBackup)
            }
        }
    }
    
    func stop() {
        geolocationManager?.updateDelegate = nil
        
        motionActivityContext.stopActivityUpdates()
    }
    
    // MARK: - Instance Methods
    
    @MainActor
    func clearCache() -> Bool {
        let deleted = AppContext.shared.dataServices.spatialCache.clearCacheFiles()
        
        if deleted {
            GDLogSpatialDataVerbose("Cache deleted!")
        } else {
            GDLogSpatialDataError("Unable to delete one or more cache files")
        }
        
        // Safe synchronous mutation on main actor; barrier no longer needed
        tiles.removeAll()
        tileSnapshotCacheByTile.removeAll()
        referenceEntityCache.removeAll()
        genericLocationCache.removeAll()
        
        SpatialDataContextRuntime.clearCalloutHistory()
        
        if let loc = geolocationManager?.location {
            updateSpatialDataAsync(location: loc, reloadPORs: true)
        }

        return deleted
    }
    
    func getDataView(for location: CLLocation, searchDistance: CLLocationDistance = SpatialDataContext.initialPOISearchDistance) -> SpatialDataViewProtocol? {
        let tile = VectorTile.tileForLocation(location, zoom: Self.zoomLevel)
        guard SpatialDataContext.isCached(tile: tile) else {
            return nil
        }

        return SpatialDataView(tiles: cachedTileSnapshots(around: location, radius: searchDistance),
                               markedPoints: cachedMarkers(near: location, range: searchDistance),
                               genericLocations: cachedGenericLocations(near: location, range: searchDistance),
                               destination: activeDestinationPOI)
    }

    func getDataViewAsync(for location: CLLocation,
                          searchDistance: CLLocationDistance = SpatialDataContext.initialPOISearchDistance) async -> SpatialDataViewProtocol? {
        let tile = VectorTile.tileForLocation(location, zoom: Self.zoomLevel)
        guard SpatialDataContext.isCached(tile: tile) else {
            return nil
        }

        let graph = AppContext.shared.dataServices.spatialGraphRead
        let tileSnapshots = await graph.tileSnapshots(around: location, radius: searchDistance, zoomLevel: Self.zoomLevel)
        let markedPoints = await graph.markersNear(location.coordinate, range: searchDistance)
        let genericLocations = await graph.genericLocations(near: location, range: searchDistance)

        return SpatialDataView(tiles: tileSnapshots,
                               markedPoints: markedPoints,
                               genericLocations: genericLocations,
                               destination: activeDestinationPOI)
    }
    
    func getCurrentDataView(searchDistance: CLLocationDistance = SpatialDataContext.initialPOISearchDistance) -> SpatialDataViewProtocol? {
        guard let location = currentLocation else {
            return nil
        }
        
        return getDataView(for: location, searchDistance: searchDistance)
    }

    func getCurrentDataViewAsync(searchDistance: CLLocationDistance = SpatialDataContext.initialPOISearchDistance) async -> SpatialDataViewProtocol? {
        guard let location = currentLocation else {
            return nil
        }

        return await getDataViewAsync(for: location, searchDistance: searchDistance)
    }
    
    @MainActor
    func getCurrentDataView(initialSearchDistance: CLLocationDistance = SpatialDataContext.initialPOISearchDistance, shouldExpandDataView: (SpatialDataViewProtocol) -> Bool) -> SpatialDataViewProtocol? {
        // Fetch cached data
        var expansions = 0
        var range = initialSearchDistance
        var dataView = getCurrentDataView(searchDistance: range)
        
        // Load Nearby
        //
        // Progressively expand search distance until 50 results are returned of
        // seach distance reaches `cacheDistance`.
        while range <= Self.cacheDistance {
            defer {
                range += Self.expansionPOISearchDistance
            }
            
            // Get the spatial data view and filter POIs into quadrants
            dataView = getCurrentDataView(searchDistance: range)
            
            guard let dataView = dataView else {
                return nil
            }
            
            if shouldExpandDataView(dataView) {
                expansions += 1
                continue
            }
            
            break
        }
        
        return dataView
    }
    
    func checkServiceConnection(completionHandler: @escaping (_ success: Bool) -> Void) {
        guard let tile = currentTile else {
            completionHandler(false)
            return
        }
        
        serviceModel.getTileData(tile: tile, categories: [:], queue: networkQueue) { (statusCode, data, error) in
            // Make sure we don't encounter errors and successfully got the tile
            guard error == nil, statusCode == .success, data != nil else {
                completionHandler(false)
                return
            }
            
            completionHandler(true)
        }
    }
    
    private func scheduleErrorRecovery() {
        GDATelemetry.track("services.error.scheduling_retry")
        
        errorRecoveryTask?.cancel()
        errorRecoveryTask = Task { [weak self] in
            // Sleep for configured recovery delay
            try? await Task.sleep(nanoseconds: UInt64(errorRecoveryDelay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self = self else { return }
                guard let location = self.currentLocation, self.deviceContext.isNetworkConnectionAvailable else {
                    // Retry scheduling if prerequisites not met
                    self.scheduleErrorRecovery()
                    return
                }
                GDLogAppVerbose("RECOVERY: Running network error recovery. Attempting to download data.")
                self.updateSpatialDataAsync(location: location)
            }
        }
    }
    
    func updateSpatialData(at location: CLLocation, completion: @escaping () -> Void) -> Progress? {
        let dispatchGroup = DispatchGroup()
        let progress = updateSpatialDataAsync(location: location, overridePrioritizeCurrent: false, dispatchGroup: dispatchGroup)
        
        if let progress = progress {
            dispatchGroup.notify(queue: DispatchQueue.main, execute: {
                completion()
            })
            
            return progress
        } else {
            // If data for the given location is already cached,
            // return immediately
            completion()
            return nil
        }
    }
    
    @discardableResult
    fileprivate func updateSpatialDataAsync(location: CLLocation, reloadPORs: Bool = false, overridePrioritizeCurrent: Bool? = nil, dispatchGroup: DispatchGroup? = nil) -> Progress? {
        let current = VectorTile.tileForLocation(location, zoom: Self.zoomLevel)
        let currentCached = SpatialDataContext.isCached(tile: current)
        var trackedTilesChanged = false
        
        if let overridePrioritizeCurrent = overridePrioritizeCurrent {
            prioritize = overridePrioritizeCurrent
        } else {
            // Only prioritize the current tile if we don't have it cached and we aren't currently clearing and rebuilding the cache
            prioritize = !currentCached && !reloadPORs
        }
        
        let checked: Bool
        if fetchingTiles {
            checked = false
        } else {
            // Update the time/location filter
            updateFilter.update(location: location)
            
            // Figure out which tiles we need to fetch
            let previousTiles = tiles
            (tiles, toFetch) = SpatialDataContext.checkForTiles(location: location,
                                                               tiles: tiles,
                                                               includePORs: reloadPORs,
                                                               prioritizeCurrent: prioritize,
                                                               destinationCoordinate: activeDestinationPOI?.centroidCoordinate)
            trackedTilesChanged = previousTiles != tiles
            
            // Update tile fetching state
            fetchingTiles = true
            canceledTilesCount = 0
            expectedTilesCount = tiles.count + toFetch.count
            originalRequestLocation = location
            
            checked = true
        }
        
        // Only allow one update to occur at a time
        guard checked else {
            // If the current tile is already cached, pass on the location update immediately
            if currentCached {
                notifyLocationUpdated(location)
            }
            
            // There are no tiles to fetch
            return nil
        }
        
        // Make sure there are tiles we need to cache
        guard toFetch.count > 0 else {
            GDLogSpatialDataVerbose("No new tiles to fetch")
            
            fetchingTiles = false
            
            state = .ready
            notifyLocationUpdated(location, tilesChanged: trackedTilesChanged)
            
            // There are no tiles to fetch
            return nil
        }
        
        // We are fetching tiles, but if we already have the current tile, pass on the location update immediately
        if !toFetch.contains(current) {
            notifyLocationUpdated(location)
        }
        
        // We actually have some tiles to fetch
        GDLogSpatialDataVerbose("Fetching \(self.toFetch.count) tiles.")
        
        state = .loading
        
        // Enter the dispatch group for each tile
        toFetch.forEach { _ in dispatchGroup?.enter() }
        
        let progress = Progress(totalUnitCount: Int64(toFetch.count))
        
        for tile in toFetch {
            if !SpatialDataContext.needsFetching(tile: tile) {
                processFetchedTile(tile, dispatchGroup: dispatchGroup, progress: progress)
            } else {
                fetchTileAsync(tile, dispatchGroup: dispatchGroup, progress: progress)
            }
        }
        
        return progress
    }
    
    private func fetchTileAsync(_ tile: VectorTile, retryCount: UInt = 0, dispatchGroup: DispatchGroup?, progress: Progress?) {
        guard let categories = superCategories else {
            self.processFetchedTile(tile, retryCount: retryCount, error: SpatialDataContextError.noCategories, dispatchGroup: dispatchGroup, progress: progress)
            return
        }
        
        serviceModel.getTileData(tile: tile, categories: categories, queue: networkQueue) { [weak self] (statusCode, data, error) in
            let deliverResult: (Error?) -> Void = { maybeError in
                Task { [weak self] in
                    await MainActor.run {
                        guard let self = self else {
                            progress?.completedUnitCount += 1
                            dispatchGroup?.leave()
                            return
                        }
                        self.processFetchedTile(tile, retryCount: retryCount, error: maybeError, dispatchGroup: dispatchGroup, progress: progress)
                    }
                }
            }
            
            guard error == nil else {
                deliverResult(error)
                return
            }
            
            guard statusCode == .success else {
                SpatialDataContext.extendTileExpiration(tile)
                deliverResult(nil)
                return
            }
            
            guard let fetchedTile = data else {
                deliverResult(SpatialDataContextError.missingData)
                return
            }
            
            SpatialDataContext.storeTile(tile, fetchedTile: fetchedTile, categories: categories)
            deliverResult(nil)
        }
    }
    
    private func processFetchedTile(_ tile: VectorTile, retryCount: UInt = 0, error: Error? = nil, dispatchGroup: DispatchGroup?, progress: Progress?) {
        let loc = currentLocation ?? originalRequestLocation
        
        // If error is not nil, we were unable to get the tile
        if error != nil {
            // RECURSIVE: Retry the call up to three times total, and then cancel the call (a.k.a. give up and admit defeat)
            if retryCount < 2 {
                fetchTileAsync(tile, retryCount: (retryCount + 1), dispatchGroup: dispatchGroup, progress: progress)
                return
            }
            
            GDLogSpatialDataError("Unable to fetch tile \(tile.quadKey). Cancelling")
            
            canceledTilesCount += 1
            
            if tile == currentTile {
                // The user is in an unsupported region, or has no internet, or Azure is down...
                state = .error
            }
        } else {
            // We got the tile
            _ = tiles.insert(tile)
            
            // If the tile we just fetched is the current tile (the tile the user is
            // currently in), immediately pass on the location update...
            if tile == currentTile, let location = loc {
                notifyLocationUpdated(location, tilesChanged: true)
            }
        }
        
        let tilesCount = tiles.count
        
        // If we have fetched all of the tiles (minus the ones we had to cancel), then we are ready to finish up
        if expectedTilesCount == tilesCount + canceledTilesCount {
            fetchingTiles = false
            
            GDLogSpatialDataVerbose("Requested \(toFetch.count) tiles; Canceled \(canceledTilesCount); \(tilesCount) tiles ready.")
            
            if prioritize, let location = loc {
                updateSpatialDataAsync(location: location)
            }
            
            if state != .error {
                state = .ready
            }
            
            if let location = loc {
                notifyLocationUpdated(location, tilesChanged: true)
            }
        }
        
        progress?.completedUnitCount += 1
        dispatchGroup?.leave()
    }
    
    fileprivate func notifyLocationUpdated(_ location: CLLocation, tilesChanged: Bool = false) {
        locationUpdateRevision += 1
        let revision = locationUpdateRevision

        let dispatchUpdate = { [self] in
            SpatialDataContextRuntime.processEvent(LocationUpdatedEvent(location))

            NotificationCenter.default.post(name: Notification.Name.locationUpdated,
                                            object: self,
                                            userInfo: [SpatialDataContext.Keys.location: location])

            if tilesChanged {
                NotificationCenter.default.post(name: Notification.Name.tilesDidUpdate, object: self, userInfo: nil)
            }
        }

        guard tilesChanged || tileSnapshotCacheByTile.isEmpty else {
            dispatchUpdate()
            return
        }

        Task { @MainActor [weak self] in
            guard let self else {
                return
            }

            await self.refreshSyncSpatialCaches(around: location)

            guard revision == self.locationUpdateRevision else {
                return
            }

            dispatchUpdate()
        }
    }
    
    @MainActor
    @objc private func onNetworkConnectionDidChange(_ notification: NSNotification) {
        guard SpatialDataContextRuntime.isApplicationInNormalState() else {
            return
        }
        
        guard let isNetworkConnectionAvailable = notification.userInfo?[UIDeviceManager.Keys.isNetworkAvailable] as? Bool else {
            return
        }
        
        if isNetworkConnectionAvailable == true {
            // When the type of internet connection changes (WiFi or Cellular), kick off
            // a new spatial data update. This should help solve edge cases when the user
            // purposefully turns off wifi when having wifi network authentication issues
            guard let location = currentLocation else {
                return
            }
            
            errorRecoveryTask?.cancel()
            
            updateSpatialDataAsync(location: location)
        }
    }
    
    // MARK: - Class Methods
    
    /// Checks if the tile is in the cache
    /// - Parameter tile: The VectorTile to check for
    private class func isCached(tile: VectorTile) -> Bool {
        do {
            let fetchStatus = try AppContext.shared.dataServices.spatialCache.tileFetchStatus(for: tile)
            let isCached = fetchStatus != .missing

            GDLogSpatialDataVerbose("\(isCached ? "Tile Hit" : "Tile Miss"): (\(tile.x), \(tile.y), \(tile.zoom))")
            return isCached
        } catch {
            GDLogSpatialDataError("Failed `isCached(tile)` with error: \(error)")
            return false
        }
    }
    
    /// Checks if the tile needs to be fetched (it either isn't in the cache or it has expired)
    /// - Parameter tile: VectorTile to check for
    private class func needsFetching(tile: VectorTile) -> Bool {
        do {
            let fetchStatus = try AppContext.shared.dataServices.spatialCache.tileFetchStatus(for: tile)
            let needsFetching = fetchStatus != .current

            if fetchStatus == .stale {
                GDLogSpatialDataVerbose("Tile Expired: (\(tile.x), \(tile.y), \(tile.zoom))")
            } else {
                GDLogSpatialDataVerbose("\(needsFetching ? "Tile Miss" : "Tile Hit"): (\(tile.x), \(tile.y), \(tile.zoom))")
            }

            return needsFetching
        } catch {
            GDLogSpatialDataError("Failed `needsFetching(tile:)` with error: \(error)")
            return false
        }
    }
    
    private class func storeTile(_ tile: VectorTile, fetchedTile: FetchedTilePayload, categories: SuperCategories) {
        do {
            try AppContext.shared.dataServices.spatialCache.storeFetchedTile(tile,
                                                                     parsedData: fetchedTile.parsedData,
                                                                     etag: fetchedTile.etag,
                                                                     superCategories: categories)
        } catch {
            GDLogSpatialDataWarn("Unable to store tile (\(tile.x), \(tile.y), \(tile.zoom))")
        }
        
        GDLogSpatialDataVerbose("Tile Add/Update: (\(tile.x), \(tile.y), \(tile.zoom))")
    }
    
    /// Given the user's location and the current set of tiles we have loaded and are tracking, this
    /// method returns the remaining set of tiles we should continue to track, and the list of new
    /// tiles we need to download.
    ///
    /// - Parameters:
    ///   - location: User's current location
    ///   - tiles: The set of tiles currently downloaded around the user
    /// - Returns: The set of tiles currently downloaded that should still be tracked, and a list of new tiles to download and track.
    class func checkForTiles(location: CLLocation, tiles: Set<VectorTile>, includePORs: Bool, prioritizeCurrent: Bool = false, destinationCoordinate: CLLocationCoordinate2D? = nil) -> (Set<VectorTile>, [VectorTile]) {
        guard !prioritizeCurrent else {
            var needed = [VectorTile.tileForLocation(location, zoom: Self.zoomLevel)]
            
            if includePORs {
                needed = Array(AppContext.shared.dataServices.spatialCache.trackedTiles(at: Self.zoomLevel,
                                                                                destinationCoordinate: destinationCoordinate).union(needed))
            }
            
            return (Set<VectorTile>(), needed)
        }
        
        var neededTiles = VectorTile.tilesForRegion(location, radius: Self.cacheDistance, zoom: Self.zoomLevel)
        
        if includePORs {
            neededTiles = Array(AppContext.shared.dataServices.spatialCache.trackedTiles(at: Self.zoomLevel,
                                                                                 destinationCoordinate: destinationCoordinate).union(neededTiles))
        }
        
        let remainingTiles = Set(tiles.filter { neededTiles.contains($0) }) // Remove tile we don't need anymore
        let missingTiles = neededTiles.filter { !remainingTiles.contains($0) } // Get the tiles we need but don't have
        
        return (remainingTiles, missingTiles)
    }
    
    private class func extendTileExpiration(_ tile: VectorTile) {
        do {
            try AppContext.shared.dataServices.spatialCache.refreshCachedTile(tile)
        } catch {
            GDLogSpatialDataWarn("Unable to extend tile's expiration (\(tile.x), \(tile.y), \(tile.zoom))")
        }
    }
    
    private class func expireAllTiles() {
        GDLogAppInfo("Expiring all stored tiles")
        
        do {
            try AppContext.shared.dataServices.spatialCache.expireCachedTiles()
        } catch {
            GDLogAppError("Unable to expire all tiles...")
        }
    }
    
    private class func loadDefaultCategories() -> SuperCategories? {
        GDLogAppInfo("Loading default super categories")
        
        guard let path = Bundle.main.path(forResource: "categories", ofType: "json") else {
            GDLogAppError("Soundscape must have categories! Couldn't load default categories")
            return nil
        }
        
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            GDLogAppError("Soundscape must have categories! Couldn't load default categories")
            return nil
        }
        
        guard let (version, categories) = SuperCategory.parseCategories(from: data) else {
            GDLogAppError("Soundscape must have categories! Couldn't parse default categories")
            return nil
        }
        
        guard categories.count > 0 else {
            GDLogAppError("Soundscape must have categories! There must be 1 or more default categories")
            return nil
        }
        
        // Get the current version of the categories file
        let currentVersion = UserDefaults.standard.integer(forKey: Keys.categoriesVersion)
        
        guard currentVersion != 0 else {
            // This is the first time the file has been read. Save the version number.
            UserDefaults.standard.set(version, forKey: Keys.categoriesVersion)
            return categories
        }
        
        // Check if the version has changed
        if currentVersion != version {
            // The version has changed, expire tiles to make sure they reload with appropriately assigned super categories
            UserDefaults.standard.set(version, forKey: Keys.categoriesVersion)
            expireAllTiles()
        }
        
        return categories
    }

    @MainActor
    @objc private func handleMarkerDataDidChange() {
        guard let location = currentLocation ?? originalRequestLocation else {
            return
        }

        Task { @MainActor [weak self] in
            await self?.refreshReferenceCaches(around: location)
        }
    }

    func loadedPointOfInterest(byKey key: String) -> POI? {
        if let activeDestinationPOI, activeDestinationPOI.key == key {
            return activeDestinationPOI
        }

        if let genericLocation = genericLocationCache.first(where: { $0.key == key }) {
            return genericLocation
        }

        for tileSnapshot in loadedTileSnapshots {
            if let pointOfInterest = tileSnapshot.pointsOfInterest.first(where: { $0.key == key }) {
                return pointOfInterest
            }
        }

        return nil
    }

    func loadedIntersections(forRoadKey key: String) -> [Intersection] {
        var intersections: [Intersection] = []
        var seenIntersectionKeys = Set<String>()

        for tileSnapshot in loadedTileSnapshots {
            for intersection in tileSnapshot.intersections
            where intersection.roadKeys.contains(key) && seenIntersectionKeys.insert(intersection.key).inserted {
                intersections.append(intersection)
            }
        }

        return intersections
    }

    func loadedRoads(forIntersectionKey key: String) -> [Road] {
        let tileSnapshots = loadedTileSnapshots
        let roadsByKey = Dictionary(uniqueKeysWithValues: tileSnapshots
            .flatMap(\.roads)
            .map { ($0.key, $0) })

        guard let intersection = tileSnapshots
            .flatMap(\.intersections)
            .first(where: { $0.key == key }) else {
            return []
        }

        return intersection.roadKeys.compactMap { roadsByKey[$0] }
    }

    private func cachedTileSnapshots(around location: CLLocation,
                                     radius: CLLocationDistance) -> [SpatialDataTileSnapshot] {
        VectorTile.tilesForRegion(location, radius: radius, zoom: Self.zoomLevel)
            .compactMap { tileSnapshotCacheByTile[$0] }
    }

    private func cachedMarkers(near location: CLLocation,
                               range: CLLocationDistance) -> [ReferenceEntity] {
        let origin = location.coordinate.ssGeoCoordinate
        return referenceEntityCache.filter {
            SSGeoMath.distanceMeters(from: $0.coordinate, to: origin) <= range
        }
    }

    private func cachedGenericLocations(near location: CLLocation,
                                        range: CLLocationDistance) -> [POI] {
        return genericLocationCache.filter {
            $0.distanceToClosestLocation(from: location, useEntranceIfAvailable: true) <= range
        }
    }

    private var loadedTileSnapshots: [SpatialDataTileSnapshot] {
        tileSnapshotCacheByTile.values.sorted { $0.tile.quadKey < $1.tile.quadKey }
    }

    private func refreshSyncSpatialCaches(around location: CLLocation) async {
        let tileSnapshots = await AppContext.shared.dataServices.spatialGraphRead.tileSnapshots(around: location,
                                                                                        radius: Self.cacheDistance,
                                                                                        zoomLevel: Self.zoomLevel)
        tileSnapshotCacheByTile = Dictionary(uniqueKeysWithValues: tileSnapshots.map { ($0.tile, $0) })
        await refreshReferenceCaches(around: location)
    }

    private func refreshReferenceCaches(around location: CLLocation) async {
        referenceEntityCache = await AppContext.shared.dataServices.references.referenceEntities()
        genericLocationCache = await AppContext.shared.dataServices.spatialGraphRead.genericLocations(near: location,
                                                                                              range: nil)
    }
        
}

extension SpatialDataContext: GeolocationManagerUpdateDelegate {
    
    @MainActor
    func didUpdateLocation(_ location: CLLocation) {
        currentLocation = location
        
        SpatialDataContextRuntime.updateAudioEngineUserLocation(location)
        
        guard superCategories != nil else {
            GDLogSpatialDataVerbose("Location updated - Skipping data update (super categories nil)")
            notifyLocationUpdated(location)
            return
        }
        
        if state == .waitingForLocation {
            // We have a location now so we shouldn't be waiting in this state any more
            state = .ready
        }
        
        guard deviceContext.isNetworkConnectionAvailable && updateFilter.shouldUpdate(location: location) else {
            // This case is very common, so we don't output a log statement here...
            notifyLocationUpdated(location)
            return
        }
        
        updateSpatialDataAsync(location: location)
    }
    
}

extension SpatialDataContext {
    
    @objc private func handleCloudKeyValueStoreDidChange(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
            let changeReason = userInfo[CloudKeyValueStore.NotificationKeys.reason] as? CloudKeyValueStoreChangeReason,
            let cloudStore = notification.object as? CloudKeyValueStore else {
                GDLogAppError("Unable to handle cloud key-value store did changed notification")
                return
        }

        let changedKeys = userInfo[CloudKeyValueStore.NotificationKeys.changedKeys] as? [String]
        
        switch changeReason {
        case .initialSync, .serverChanged:
            // Sync only changed keys when provided, otherwise fallback to full import semantics.
            Task { @MainActor in
                await cloudStore.syncReferenceEntitiesAsync(reason: changeReason, changedKeys: changedKeys)
                await cloudStore.syncRoutesAsync(reason: changeReason, changedKeys: changedKeys)
            }
        case .accountChanged:
            // Sync all entities.
            Task { @MainActor in
                await cloudStore.syncReferenceEntitiesAsync(reason: changeReason)
                await cloudStore.syncRoutesAsync(reason: changeReason)
            }
        case .quotaViolationChange:
            showQuotaViolationAlert()
        }
    }
    
    private func showQuotaViolationAlert() {
        guard let rootViewController = UIApplication.shared.delegate?.window??.rootViewController else { return }
        
        let alertController = UIAlertController(title: GDLocalizedString("icloud.kv_store.quota_violation_alert.title"),
                                                message: GDLocalizedString("icloud.kv_store.quota_violation_alert.message"),
                                                preferredStyle: .alert)
        alertController.addAction(UIAlertAction(title: GDLocalizationUnnecessary("Dismiss"), style: .cancel, handler: nil))
        
        rootViewController.present(alertController, animated: true, completion: nil)
    }
    
}
