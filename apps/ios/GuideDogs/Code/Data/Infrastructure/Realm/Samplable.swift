//
//  Samplable.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import CoreLocation
import Foundation
import SSDataContracts
import SwiftUI
import SSGeo
import SoundscapeIOSData
import struct SSDataDomain.ReferenceEntity

protocol Samplable {
    associatedtype Item
    static var sample: Item { get }
    static var samples: [Item] { get }
}

extension CLLocation: Samplable {
    static var samples: [CLLocation] { [sample] }

    static var sample: CLLocation {
        // Near 9th Ave N and Harrison in SLU Seattle
        CLLocation(latitude: 47.622491, longitude: -122.339840)
    }
}

private enum SpatialPreviewFixture {
    static let sampleMarker = makeReferenceEntity(
        id: "preview-marker-1",
        coordinate: .init(latitude: 47.622918, longitude: -122.338521),
        nickname: "Republic",
        estimatedAddress: "429 Westlake Ave N, Seattle, WA 98109",
        annotation: "This is my favorite restaurant",
        isNew: true
    )

    static let secondaryMarker = makeReferenceEntity(
        id: "preview-marker-2",
        coordinate: .init(latitude: 47.618433, longitude: -122.338346),
        nickname: "Grocery Store",
        estimatedAddress: nil,
        annotation: nil,
        isNew: true
    )

    static let tertiaryMarker = makeReferenceEntity(
        id: "preview-marker-3",
        coordinate: .init(latitude: 47.620226, longitude: -122.349204),
        nickname: "Space Needle",
        estimatedAddress: "400 Broad St, Seattle, WA 98109",
        annotation: nil,
        isNew: false
    )

    static let quaternaryMarker = makeReferenceEntity(
        id: "preview-marker-4",
        coordinate: .init(latitude: 47.627578, longitude: -122.337055),
        nickname: "Museum of History & Industry",
        estimatedAddress: nil,
        annotation: nil,
        isNew: false
    )

    static let markers: [ReferenceEntity] = [
        sampleMarker,
        secondaryMarker,
        tertiaryMarker,
        quaternaryMarker,
    ]

    static let route = Route(
        id: "preview-route-1",
        name: "Seattle Sightseeing Tour",
        routeDescription: "This is a little walk through Seattle's South Lake Union neighborhood",
        waypoints: [
            RouteWaypoint(index: 0, markerId: sampleMarker.id, importedReferenceEntity: nil),
            RouteWaypoint(index: 1, markerId: secondaryMarker.id, importedReferenceEntity: nil),
            RouteWaypoint(index: 2, markerId: tertiaryMarker.id, importedReferenceEntity: nil),
            RouteWaypoint(index: 3, markerId: quaternaryMarker.id, importedReferenceEntity: nil),
        ],
        firstWaypointLatitude: sampleMarker.coordinate.latitude,
        firstWaypointLongitude: sampleMarker.coordinate.longitude,
        isNew: false
    )

    static func makeReferenceEntity(
        id: String,
        coordinate: SSGeoCoordinate,
        nickname: String?,
        estimatedAddress: String?,
        annotation: String?,
        isNew: Bool
    ) -> ReferenceEntity {
        ReferenceEntity(
            id: id,
            entityKey: nil,
            lastUpdatedDate: nil,
            lastSelectedDate: nil,
            isNew: isNew,
            isTemp: false,
            coordinate: coordinate,
            nickname: nickname,
            estimatedAddress: estimatedAddress,
            annotation: annotation
        )
    }
}

@MainActor
private final class PreviewSpatialContractStore: SoundscapeIOSData.SpatialReadContract,
                                                 SoundscapeIOSData.SpatialWriteContract,
                                                 SoundscapeIOSData.SpatialMaintenanceWriteContract,
                                                 RouteStorageService,
                                                 ReferenceStorageService,
                                                 PointOfInterestStorageService,
                                                 SpatialGraphReadService {
    private var routesByID: [String: Route]
    private var referenceByID: [String: ReferenceEntity]

    init() {
        routesByID = [SpatialPreviewFixture.route.id: SpatialPreviewFixture.route]
        referenceByID = Dictionary(uniqueKeysWithValues: SpatialPreviewFixture.markers.map { ($0.id, $0) })
    }

    func routes() async -> [Route] {
        routesByID.values.sorted { $0.name < $1.name }
    }

    func route(byKey key: String) async -> Route? {
        routesByID[key]
    }

    func routeMetadata(byKey key: String) async -> SSDataContracts.RouteReadMetadata? {
        guard let route = routesByID[key] else {
            return nil
        }

        return SSDataContracts.RouteReadMetadata(id: route.id, lastUpdatedDate: route.lastUpdatedDate)
    }

    func routeParameters(byKey key: String, context: RouteParameters.Context) async -> RouteParameters? {
        guard let route = routesByID[key] else {
            return nil
        }

        let waypoints = route.waypoints.compactMap { waypoint -> RouteWaypointParameters? in
            if context == .backup {
                return RouteWaypointParameters(index: waypoint.index, markerId: waypoint.markerId, marker: nil)
            }

            guard let marker = referenceByID[waypoint.markerId] else {
                return nil
            }

            return RouteWaypointParameters(
                index: waypoint.index,
                markerId: waypoint.markerId,
                marker: MarkerParameters(
                    id: marker.id,
                    nickname: marker.nickname,
                    annotation: marker.annotation,
                    estimatedAddress: marker.estimatedAddress,
                    lastUpdatedDate: marker.lastUpdatedDate,
                    location: .init(
                        name: displayName(for: marker),
                        address: marker.estimatedAddress,
                        coordinate: .init(latitude: marker.latitude, longitude: marker.longitude),
                        entity: nil
                    )
                )
            )
        }

        guard waypoints.count == route.waypoints.count else {
            return nil
        }

        return RouteParameters(
            id: route.id,
            name: route.name,
            routeDescription: route.routeDescription,
            waypoints: waypoints,
            createdDate: context == .backup ? route.createdDate : nil,
            lastUpdatedDate: context == .backup ? route.lastUpdatedDate : nil,
            lastSelectedDate: context == .backup ? route.lastSelectedDate : nil
        )
    }

    func routeParametersForBackup() async -> [RouteParameters] {
        var parameters: [RouteParameters] = []

        for route in await routes() {
            if let parameter = await routeParameters(byKey: route.id, context: .backup) {
                parameters.append(parameter)
            }
        }

        return parameters
    }

    func routes(containingMarkerID markerID: String) async -> [Route] {
        routesByID.values
            .filter { route in route.waypoints.contains(where: { $0.markerId == markerID }) }
            .sorted { $0.name < $1.name }
    }

    func referenceEntity(byID id: String) async -> ReferenceEntity? {
        referenceByID[id]
    }

    func referenceCallout(byID id: String) async -> SSDataContracts.ReferenceCalloutReadData? {
        guard let reference = referenceByID[id] else {
            return nil
        }

        return SSDataContracts.ReferenceCalloutReadData(name: displayName(for: reference), superCategory: SuperCategory.places.rawValue)
    }

    func distanceToClosestLocation(forMarkerID id: String, from location: SSGeoLocation) async -> Double? {
        guard let reference = referenceByID[id] else {
            return nil
        }

        return SSGeoMath.distanceMeters(from: location.coordinate, to: reference.coordinate)
    }

    func referenceMetadata(byID id: String) async -> SSDataContracts.ReferenceReadMetadata? {
        guard let reference = referenceByID[id] else {
            return nil
        }

        return SSDataContracts.ReferenceReadMetadata(id: reference.id, lastUpdatedDate: reference.lastUpdatedDate)
    }

    func referenceMetadata(byEntityKey key: String) async -> SSDataContracts.ReferenceReadMetadata? {
        guard let reference = referenceByID.values.first(where: { $0.entityKey == key }) else {
            return nil
        }

        return SSDataContracts.ReferenceReadMetadata(id: reference.id, lastUpdatedDate: reference.lastUpdatedDate)
    }

    func markerParameters(byID id: String) async -> MarkerParameters? {
        guard let reference = referenceByID[id] else {
            return nil
        }

        return markerParameters(for: reference)
    }

    func markerParameters(byCoordinate coordinate: SSGeoCoordinate) async -> MarkerParameters? {
        guard let reference = referenceByID.values.first(where: { $0.coordinate == coordinate }) else {
            return nil
        }

        return markerParameters(for: reference)
    }

    func markerParameters(byEntityKey key: String) async -> MarkerParameters? {
        guard let reference = referenceByID.values.first(where: { $0.entityKey == key }) else {
            return nil
        }

        return markerParameters(for: reference)
    }

    func markerParametersForBackup() async -> [MarkerParameters] {
        referenceByID.values.sorted { $0.id < $1.id }.map(markerParameters(for:))
    }

    func referenceEntity(byEntityKey key: String) async -> ReferenceEntity? {
        referenceByID.values.first(where: { $0.entityKey == key })
    }

    func referenceEntity(byCoordinate coordinate: SSGeoCoordinate) async -> ReferenceEntity? {
        referenceByID.values.first(where: { $0.coordinate == coordinate })
    }

    func referenceEntity(byGenericLocation location: GenericLocation) async -> ReferenceEntity? {
        let coordinate = location.location.coordinate.ssGeoCoordinate
        return referenceByID.values.first(where: { $0.coordinate == coordinate })
    }

    func referenceEntities() async -> [ReferenceEntity] {
        referenceByID.values.sorted { $0.id < $1.id }
    }

    func cachedAddressRecords() async -> [SSDataContracts.AddressCacheRecord] {
        []
    }

    func recentlySelectedPOIs() async -> [POI] {
        []
    }

    func estimatedAddress(near location: SSGeoLocation) async -> SSDataContracts.EstimatedAddressReadData? {
        nil
    }

    func referenceEntities(near coordinate: SSGeoCoordinate, rangeMeters: Double) async -> [ReferenceEntity] {
        referenceByID.values
            .filter { SSGeoMath.distanceMeters(from: $0.coordinate, to: coordinate) <= rangeMeters }
            .sorted { $0.id < $1.id }
    }

    func poi(byKey key: String) async -> POI? {
        guard let reference = referenceByID.values.first(where: { $0.entityKey == key }) else {
            return nil
        }

        return GenericLocation(ref: reference)
    }

    func syncPointOfInterest(byKey key: String?) -> POI? {
        guard let key,
              let reference = referenceByID.values.first(where: { $0.entityKey == key }) else {
            return nil
        }

        return GenericLocation(ref: reference)
    }

    func road(byKey key: String) async -> Road? {
        nil
    }

    func syncRoadType(forKey key: String) -> String? {
        nil
    }

    func roadType(forKey key: String) async -> String? {
        nil
    }

    func syncRoadIsRoundabout(forKey key: String) -> Bool {
        false
    }

    func roadIsRoundabout(forKey key: String) async -> Bool {
        false
    }

    func syncRoadCoordinates(forKey key: String) -> [CLLocationCoordinate2D]? {
        nil
    }

    func roadCoordinates(forKey key: String) async -> [SSGeoCoordinate]? {
        nil
    }

    func syncIntersections(forRoadKey key: String) -> [Intersection] {
        []
    }

    func intersections(forRoadKey key: String) async -> [Intersection] {
        []
    }

    func syncRoads(forIntersectionKey key: String) -> [Road] {
        []
    }

    func roads(forIntersectionKey key: String) async -> [Road] {
        []
    }

    func syncTileSnapshots(around location: CLLocation,
                           radius: CLLocationDistance,
                           zoomLevel: UInt) -> [SpatialDataTileSnapshot] {
        []
    }

    func tileSnapshots(around location: SSGeoLocation,
                       radiusMeters: Double,
                       zoomLevel: UInt) async -> [SpatialDataTileSnapshot] {
        []
    }

    func syncMarkersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity] {
        referenceByID.values
            .filter { SSGeoMath.distanceMeters(from: $0.coordinate, to: coordinate.ssGeoCoordinate) <= range }
            .sorted { $0.id < $1.id }
    }

    func tiles(forDestinations: Bool, forReferences: Bool, at zoomLevel: UInt, destination: ReferenceEntity?) async -> Set<VectorTile> {
        []
    }

    func syncGenericLocations(near location: CLLocation, range: CLLocationDistance?) -> [POI] {
        let maxRange = range ?? .greatestFiniteMagnitude

        return referenceByID.values.compactMap { reference in
            let distance = SSGeoMath.distanceMeters(from: location.coordinate.ssGeoCoordinate, to: reference.coordinate)
            guard distance <= maxRange else {
                return nil
            }

            return GenericLocation(ref: reference)
        }
    }

    func genericLocations(near location: SSGeoLocation, rangeMeters: Double?) async -> [POI] {
        let maxRange = rangeMeters ?? .greatestFiniteMagnitude

        return referenceByID.values.compactMap { reference in
            let distance = SSGeoMath.distanceMeters(from: location.coordinate, to: reference.coordinate)
            guard distance <= maxRange else {
                return nil
            }

            return GenericLocation(ref: reference)
        }
    }

    func addRoute(_ route: Route) async throws {
        routesByID[route.id] = route
    }

    func markRouteSelected(id: String) async throws {
        guard var route = routesByID[id] else {
            return
        }

        route.lastSelectedDate = Date()
        routesByID[id] = route
    }

    func deleteRoute(id: String) async throws {
        routesByID.removeValue(forKey: id)
    }

    func updateRoute(_ route: Route) async throws {
        routesByID[route.id] = route
    }

    func addReferenceEntity(entityKey: String, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        try await addReferenceEntity(
            location: GenericLocation(lat: 0, lon: 0, name: nickname ?? estimatedAddress ?? "Preview Marker"),
            nickname: nickname,
            estimatedAddress: estimatedAddress,
            annotation: annotation
        )
    }

    func addReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?, annotation: String?) async throws -> String {
        let reference = makeReferenceEntity(
            id: UUID().uuidString,
            coordinate: location.location.coordinate.ssGeoCoordinate,
            nickname: nickname ?? location.name,
            estimatedAddress: estimatedAddress ?? location.addressLine,
            annotation: annotation,
            isTemp: false,
            isNew: false
        )
        referenceByID[reference.id] = reference
        return reference.id
    }

    func addTemporaryReferenceEntity(entityKey: String, estimatedAddress: String?) async throws -> String {
        try await addTemporaryReferenceEntity(
            location: GenericLocation(lat: 0, lon: 0, name: estimatedAddress ?? "Preview Beacon"),
            nickname: nil,
            estimatedAddress: estimatedAddress
        )
    }

    func addTemporaryReferenceEntity(location: GenericLocation, nickname: String?, estimatedAddress: String?) async throws -> String {
        let reference = makeReferenceEntity(
            id: UUID().uuidString,
            coordinate: location.location.coordinate.ssGeoCoordinate,
            nickname: nickname ?? location.name,
            estimatedAddress: estimatedAddress ?? location.addressLine,
            annotation: nil,
            isTemp: true,
            isNew: false
        )
        referenceByID[reference.id] = reference
        return reference.id
    }

    func updateReferenceEntity(id: String, location: SSGeoCoordinate?, nickname: String?, estimatedAddress: String?, annotation: String?) async throws {
        guard let existing = referenceByID[id] else {
            return
        }

        referenceByID[id] = makeReferenceEntity(
            id: existing.id,
            coordinate: location ?? existing.coordinate,
            nickname: nickname ?? existing.nickname,
            estimatedAddress: estimatedAddress ?? existing.estimatedAddress,
            annotation: annotation ?? existing.annotation,
            isTemp: existing.isTemp,
            isNew: existing.isNew,
            lastUpdatedDate: Date(),
            lastSelectedDate: existing.lastSelectedDate
        )
    }

    func markReferenceEntitySelected(id: String) async throws {}

    func setReferenceEntityTemporary(id: String, temporary: Bool) async throws {
        guard let existing = referenceByID[id] else {
            return
        }

        referenceByID[id] = makeReferenceEntity(
            id: existing.id,
            coordinate: existing.coordinate,
            nickname: existing.nickname,
            estimatedAddress: existing.estimatedAddress,
            annotation: existing.annotation,
            isTemp: temporary,
            isNew: existing.isNew,
            lastUpdatedDate: existing.lastUpdatedDate,
            lastSelectedDate: existing.lastSelectedDate
        )
    }

    func markPointOfInterestSelected(entityKey: String) async throws {}

    func removeReferenceEntity(id: String) async throws {
        referenceByID.removeValue(forKey: id)
    }

    func importRouteFromCloud(_ route: Route) async throws {
        routesByID[route.id] = route
    }

    func importReferenceEntityFromCloud(markerParameters: MarkerParameters, entity: POI) async throws {
        let coordinate = markerParameters.location.coordinate
        let reference = makeReferenceEntity(
            id: markerParameters.id ?? UUID().uuidString,
            coordinate: .init(latitude: coordinate.latitude, longitude: coordinate.longitude),
            nickname: markerParameters.nickname ?? entity.localizedName,
            estimatedAddress: markerParameters.estimatedAddress,
            annotation: markerParameters.annotation,
            isTemp: false,
            isNew: false
        )
        referenceByID[reference.id] = reference
    }

    func materializePointOfInterest(from location: LocationParameters) async throws -> POI {
        GenericLocation(lat: location.coordinate.latitude,
                        lon: location.coordinate.longitude,
                        name: location.name,
                        address: location.address)
    }

    func removeTemporaryReferenceEntities() async throws {
        referenceByID = referenceByID.filter { !$0.value.isTemp }
    }

    func removeAllReferenceEntities() async throws {
        referenceByID.removeAll()
    }

    func removeAllRoutes() async throws {
        routesByID.removeAll()
    }

    func clearNewReferenceEntitiesAndRoutes() async throws {
        routesByID = Dictionary(uniqueKeysWithValues: routesByID.map { id, route in
            var updatedRoute = route
            updatedRoute.isNew = false
            return (id, updatedRoute)
        })

        referenceByID = Dictionary(uniqueKeysWithValues: referenceByID.map { id, reference in
            (
                id,
                makeReferenceEntity(
                    id: reference.id,
                    coordinate: reference.coordinate,
                    nickname: reference.nickname,
                    estimatedAddress: reference.estimatedAddress,
                    annotation: reference.annotation,
                    isTemp: reference.isTemp,
                    isNew: false,
                    lastUpdatedDate: reference.lastUpdatedDate,
                    lastSelectedDate: reference.lastSelectedDate
                )
            )
        })
    }

    func restoreCachedAddresses(_ addresses: [SSDataContracts.AddressCacheRecord]) async throws {}

    func cleanCorruptReferenceEntities() async throws {}

    private func markerParameters(for reference: ReferenceEntity) -> MarkerParameters {
        MarkerParameters(
            id: reference.id,
            nickname: reference.nickname,
            annotation: reference.annotation,
            estimatedAddress: reference.estimatedAddress,
            lastUpdatedDate: reference.lastUpdatedDate,
            location: .init(
                name: displayName(for: reference),
                address: reference.estimatedAddress,
                coordinate: .init(latitude: reference.latitude, longitude: reference.longitude),
                entity: nil
            )
        )
    }

    private func displayName(for reference: ReferenceEntity) -> String {
        if let nickname = reference.nickname, !nickname.isEmpty {
            return nickname
        }

        if let estimatedAddress = reference.estimatedAddress, !estimatedAddress.isEmpty {
            return estimatedAddress
        }

        return "Preview Marker"
    }

    private func makeReferenceEntity(
        id: String,
        coordinate: SSGeoCoordinate,
        nickname: String?,
        estimatedAddress: String?,
        annotation: String?,
        isTemp: Bool,
        isNew: Bool,
        lastUpdatedDate: Date? = nil,
        lastSelectedDate: Date? = nil
    ) -> ReferenceEntity {
        ReferenceEntity(
            id: id,
            entityKey: nil,
            lastUpdatedDate: lastUpdatedDate,
            lastSelectedDate: lastSelectedDate,
            isNew: isNew,
            isTemp: isTemp,
            coordinate: coordinate,
            nickname: nickname,
            estimatedAddress: estimatedAddress,
            annotation: annotation
        )
    }
}

@MainActor
enum RealmPreviewSamples {
    static func sampleMarkerID() -> String {
        SpatialPreviewFixture.sampleMarker.id
    }

    static func secondarySampleMarkerID() -> String {
        SpatialPreviewFixture.tertiaryMarker.id
    }

    static func sampleRoute() -> Route {
        SpatialPreviewFixture.route
    }
}

extension RealmPreviewSamples {
    static func bootstrap() {
        let store = PreviewSpatialContractStore()
        StorageServiceRegistry.installDefaults(
            spatialCache: PreviewSpatialCacheMaintenanceService(),
            resolvedPointOfInterestByKey: { key in
                store.syncPointOfInterest(byKey: key)
            },
            resolvedIntersectionsForRoadKey: { key in
                store.syncIntersections(forRoadKey: key)
            },
            resolvedRoadsForIntersectionKey: { key in
                store.syncRoads(forIntersectionKey: key)
            },
            spatialGraphReadFactory: { store },
            routeStorageFactory: { store },
            referenceStorageFactory: { store },
            pointOfInterestStorageFactory: { store },
            reversedRouteFactory: { route in
                try await store.createReversedRoute(from: route)
            }
        )
    }
}

private struct PreviewSpatialCacheMaintenanceService: SpatialCacheMaintenanceService {
    @MainActor
    func clearCacheFiles() -> Bool {
        true
    }

    @MainActor
    func tileFetchStatus(for tile: VectorTile) throws -> SpatialCacheTileFetchStatus {
        .missing
    }

    @MainActor
    func storeFetchedTile(
        _ tile: VectorTile,
        parsedData json: [String: Any],
        etag: String,
        superCategories: SuperCategories
    ) throws {}

    @MainActor
    func trackedTiles(at zoomLevel: UInt, destinationCoordinate: CLLocationCoordinate2D?) -> Set<VectorTile> {
        []
    }

    @MainActor
    func refreshCachedTile(_ tile: VectorTile) throws {}

    @MainActor
    func expireCachedTiles() throws {}

    func cachedTileETag(for tile: VectorTile) throws -> String {
        ""
    }
}

@MainActor
private extension PreviewSpatialContractStore {
    func createReversedRoute(from route: Route) async throws -> Route? {
        if let reversedID = route.reversedRouteId,
           let existing = routesByID[reversedID] {
            return existing
        }

        guard !route.waypoints.isEmpty else {
            return nil
        }

        let reversedWaypoints = route.waypoints.ordered.reversed().enumerated().map { index, waypoint -> RouteWaypoint in
            var reversedWaypoint = waypoint
            reversedWaypoint.index = index
            return reversedWaypoint
        }
        let firstWaypointCoordinate = await firstWaypointCoordinate(for: reversedWaypoints.map {
            RouteWaypointParameters(index: $0.index, markerId: $0.markerId, marker: nil)
        })
        let reversedName = GDLocalizedString("routes.reverse_name_format", route.name)
        var reversed = Route(name: reversedName,
                             description: route.routeDescription,
                             waypoints: reversedWaypoints,
                             firstWaypointCoordinate: firstWaypointCoordinate)

        var finalName = reversedName
        var index = 2
        while let existing = routesByID.values.first(where: { $0.name == finalName }) {
            if existing.waypoints.ordered.map(\.markerId) == reversed.waypoints.ordered.map(\.markerId) {
                return existing
            }

            finalName = "\(reversedName) (\(index))"
            index += 1
        }

        reversed.name = finalName
        routesByID[reversed.id] = reversed

        var original = route
        original.reversedRouteId = reversed.id
        reversed.reversedRouteId = original.id
        routesByID[original.id] = original
        routesByID[reversed.id] = reversed

        return reversed
    }
}

@MainActor
extension PreviewSpatialContractStore {
    func routeIDs(sortedBy sortOrder: StorageListSortOrder, userLocation: SSGeoLocation?) async -> [String] {
        let routes = await routes()

        guard sortOrder == .distance else {
            return routes.map(\.id)
        }

        let referenceLocation = userLocation ?? SSGeoLocation(coordinate: SSGeoCoordinate(latitude: 0.0, longitude: 0.0))
        let routeDistances = await withTaskGroup(of: (id: String, distance: Double).self) { group in
            for route in routes {
                group.addTask { [self] in
                    guard let start = route.waypoints.ordered.first else {
                        return (route.id, Double.greatestFiniteMagnitude)
                    }

                    let distance = await distanceToClosestLocation(forMarkerID: start.markerId, from: referenceLocation)
                        ?? Double.greatestFiniteMagnitude
                    return (route.id, distance)
                }
            }

            var collected: [(id: String, distance: Double)] = []
            for await result in group {
                collected.append(result)
            }
            return collected
        }

        return routeDistances.sorted { $0.distance < $1.distance }.map(\.id)
    }

    func route(byID id: String) async -> Route? {
        await route(byKey: id)
    }

    func routeMetadata(byID id: String) async -> RouteReadMetadata? {
        await routeMetadata(byKey: id)
    }

    func routeParameters(byID id: String, context: RouteParameters.Context) async -> RouteParameters? {
        await routeParameters(byKey: id, context: context)
    }

    func routeParameters(for route: Route, context: RouteParameters.Context) async -> RouteParameters? {
        await routeParameters(byKey: route.id, context: context)
    }

    func firstWaypointCoordinate(for waypoints: [RouteWaypointParameters]) async -> CLLocationCoordinate2D? {
        guard let first = waypoints.min(by: { $0.index < $1.index }) else {
            return nil
        }

        if let coordinate = first.marker?.location.coordinate {
            return CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude)
        }

        return referenceByID[first.markerId]?.coordinate.clCoordinate
    }

    func containsRoute(id: String) async -> Bool {
        routesByID[id] != nil
    }

    func addRoute(_ request: RoutePersistenceRequest) async throws {
        try await addRoute(makeRoute(from: request))
    }

    func updateRoute(id: String, with request: RoutePersistenceRequest) async throws {
        try await updateRoute(makeRoute(from: request, id: id))
    }

    func importRoute(_ route: Route, with request: RoutePersistenceRequest) async throws {
        var updatedRoute = route
        updatedRoute.name = request.name
        updatedRoute.routeDescription = request.routeDescription
        updatedRoute.waypoints = request.waypoints
        updatedRoute.firstWaypointLatitude = request.firstWaypointCoordinate?.latitude
        updatedRoute.firstWaypointLongitude = request.firstWaypointCoordinate?.longitude
        routesByID[route.id] = updatedRoute
    }

    func referenceMetadataExists(id: String) async -> Bool {
        await referenceMetadata(byID: id) != nil
    }

    func routeNames(containingMarkerID markerID: String) async -> [String] {
        await routes(containingMarkerID: markerID).map(\.name)
    }

    func markerParameters(for entity: POI) async -> MarkerParameters? {
        if let location = entity as? GenericLocation {
            return await markerParameters(byCoordinate: location.geoCoordinate)
        }

        return await markerParameters(byEntityKey: entity.key)
    }

    func pointOfInterest(byKey key: String) async -> POI? {
        await poi(byKey: key)
    }

    func recentlySelectedPointsOfInterest() async -> [POI] {
        await recentlySelectedPOIs()
    }

    func pointOfInterest(byKey key: String?) async -> POI? {
        guard let key else {
            return nil
        }

        return await poi(byKey: key)
    }

    func roadCoordinates(forKey key: String) async -> [CLLocationCoordinate2D]? {
        syncRoadCoordinates(forKey: key)
    }

    func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) async -> [ReferenceEntity] {
        syncMarkersNear(coordinate, range: range)
    }

    func tileSnapshots(around location: CLLocation, radius: CLLocationDistance, zoomLevel: UInt) async -> [SpatialDataTileSnapshot] {
        syncTileSnapshots(around: location, radius: radius, zoomLevel: zoomLevel)
    }

    func genericLocations(near location: CLLocation, range: CLLocationDistance?) async -> [POI] {
        syncGenericLocations(near: location, range: range)
    }

    private func makeRoute(from request: RoutePersistenceRequest, id: String? = nil) -> Route {
        var route = Route(
            name: request.name,
            description: request.routeDescription,
            waypoints: request.waypoints,
            firstWaypointCoordinate: request.firstWaypointCoordinate?.clCoordinate
        )
        if let id {
            route.id = id
        }
        return route
    }
}
