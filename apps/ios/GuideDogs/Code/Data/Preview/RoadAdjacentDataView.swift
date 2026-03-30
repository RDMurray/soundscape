//
//  RoadAdjacentDataView.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation
import CocoaLumberjackSwift
import CoreGPX
import SSDataDomain
import SSGeo
import SSLanguage
import SoundscapeIOSData

@MainActor
private extension Intersection {
    // Some intersections can contain the same road more than once, for example if one road loops back.
    var distinctRoads: [Road] {
        var seenRoadKeys = Set<String>()

        return roads.filter { road in
            seenRoadKeys.insert(road.key).inserted
        }
    }
}

@MainActor
struct RoadAdjacentDataView: AdjacentDataView, Equatable {
    
    typealias ReferenceEntityID = String

    struct AdjacentMarkerCalloutData: Equatable {
        let id: ReferenceEntityID
        let name: String
        let superCategory: String
    }

    private struct AdjacentMarkerResolution {
        let marker: ReferenceEntity
        let calloutData: AdjacentMarkerCalloutData
    }

    /// Used to check if an adjacent has been called out within this threshold
    private static var adjacentCalloutThreshold: CLLocationDistance = CLLocationDistance.averageWalkingSpeed * 30 // 42 meters
    
    // MARK: Properties
    
    let endpoint: Intersection
    let direction: RoadDirection
    let coordinatesToEndpoint: [CLLocationCoordinate2D]
    let style: PreviewIntersectionStyle
    
    /// All valid markers that can be called out along the path to the endpoint
    let adjacent: [ReferenceEntityID]
    /// Marker callout context resolved during path scanning to avoid re-hydrating marker state later.
    let adjacentCalloutData: [AdjacentMarkerCalloutData]
    
    /// All valid markers and all previous markers that have been called out
    /// leading up to this path, that are still within a valid range.
    let adjacentCalloutLocationsHistory: [ReferenceEntityID: CLLocationCoordinate2D]
    
    // MARK: Computed Properties
    
    /// Indicates if this edge is an edge that the Street Preview supports moving along (e.g. is it a road
    /// rather than a walking path or cycleway).
    var isSupported: Bool {
        // Both checks below must pass to be considered a main edge. For example:
        //   1. a named walking path will always return `false`;
        //   2. if `SettingsContext.shared.previewIntersectionsIncludeUnnamedRoads` is set to `.standard`, an unnamed service road will return `true`;
        //   3. if it is set to `.strict`, an unnamed service road will return `false`
        
        // Walking paths, cycleways, stairs, etc. are never main edges regardless of whether they are
        // named or not (Note: this intentionally uses .standard rather than the current value of
        // `SettingsContext.shared.previewIntersectionsIncludeUnnamedRoads` since we are only concerned
        // with paths that aren't roads for this first check
        let secondaryRoadsContext: SecondaryRoadsContext = SettingsContext.shared.previewIntersectionsIncludeUnnamedRoads ? .standard : .strict
        return direction.isSupportedPreviewTraversal(context: secondaryRoadsContext)
    }
    
    // MARK: Initialization
    
    private init(intersectionSearchResult result: IntersectionSearchResult,
                 adjacentMarkers: [ReferenceEntity],
                 adjacentCalloutData: [AdjacentMarkerCalloutData],
                 from: RoadAdjacentDataView? = nil) {
        endpoint = result.intersection
        direction = RoadDirection(result.road, result.bearing, Direction(from: result.bearing))
        coordinatesToEndpoint = result.coordinatesToIntersection
        style = result.style

        adjacent = adjacentMarkers.map(\.id)
        self.adjacentCalloutData = adjacentCalloutData

        // Process the updated markers history
        adjacentCalloutLocationsHistory = RoadAdjacentDataView.updatedMarkerHistory(newMarkers: adjacentMarkers,
                                                                                    targetLocation: endpoint.coordinate,
                                                                                    from: from)
    }
    
    func decisionPointForEndpointAsync() async -> IntersectionDecisionPoint {
        await IntersectionDecisionPoint.make(node: endpoint, style: style, from: self)
    }
    
    // MARK: Callout Generation
    
    /// Generates the callouts which occur for markers adjacent to this edge in the road
    /// graph when the user is navigating along this edge to the next decision point.
    ///
    /// - Returns: Array of callouts for adjacent markers
    func makeCalloutsForAdjacents() -> [CalloutProtocol] {
        let markers = adjacentCalloutData
        
        return markers.enumerated().flatMap { (item) -> [CalloutProtocol] in
            let position = direction.bearing
            let category = SuperCategory(rawValue: item.element.superCategory) ?? .undefined
            let name = item.element.name
            
            if item.offset == 0 {
                return [
                    GlyphCallout(.preview, category.glyph, position: position),
                    StringCallout(.preview, name, position: position)
                ]
            } else {
                return [
                    GenericCallout(.preview, description: "adjacent marker") { (_, _, _) in
                        let markerGlyph = GlyphSound(category.glyph, compass: position)
                        let markerTTS = TTSSound(name, compass: position)
                        
                        guard let ttsSound = ConcatenatedSound(markerGlyph, markerTTS),
                            let layered = LayeredSound(ttsSound, GlyphSound(.travelInter, compass: position)) else {
                            return []
                        }
                        
                        return [layered]
                    }
                ]
            }
        }
    }
    
    /// Generates the callouts which occur when the user points their phone at this edge
    /// while deciding on which road to move along at a decision point.
    ///
    /// - Returns: An array of callouts for the focus event
    func makeCalloutsForFocusEvent() -> [CalloutProtocol] {
        let name = direction.localizedRoadName
        let bearing = direction.bearing
        let asset: StaticAudioEngineAsset = isSupported ? .streetFound : .roadFinderError
        
        if let compass = CardinalDirection(direction: direction.bearing) {
            return [GenericCallout(.preview, description: "street found") { (_, _, _) in
                let glyph = GlyphSound(asset, compass: bearing)
                let name = TTSSound(GDLocalizedString("preview.callout.road_finder.road", name, compass.localizedString), compass: bearing)
                
                guard let layers = LayeredSound(glyph, name) else {
                    return []
                }
                
                return [layers]
            }]
        }
        
        return [GenericCallout(.preview, description: "street found") { (_, _, _) in
            let glyph = GlyphSound(asset, compass: bearing)
            let name = TTSSound(name, compass: bearing)
            
            guard let layers = LayeredSound(glyph, name) else {
                return []
            }
            
            return [layers]
        }]
    }
    
    func makeCalloutsForLongFocusEvent(from: Intersection) -> [CalloutProtocol] {
        let bearing = direction.bearing
        
        if from.key == endpoint.key {
            // If the next intersection is the same as the current intersection, then the road loops around...
            return [GenericCallout(.preview, description: "street found - returns to current intersection") { (_, _, _) in
                let glyph = GlyphSound(.streetFound, compass: bearing)
                let name = TTSSound(GDLocalizedString("preview.callout.road_finder.intersection.same"), compass: bearing)
                
                guard let layers = LayeredSound(glyph, name) else {
                    return []
                }
                
                return [layers]
            }]
        }

        let distance = endpoint.coordinate.ssGeoCoordinate.distance(to: from.coordinate.ssGeoCoordinate)
        let formattedDistance = LanguageFormatter.formattedDistance(from: distance)
        let distanceCallout = StringCallout(.preview, formattedDistance, position: bearing)
        
        if style == .roadEnd {
            let roadEndCallout = GenericCallout(.preview, description: "street found") { (_, _, _) in
                let glyph = GlyphSound(.streetFound, compass: bearing)
                let name = TTSSound(GDLocalizedString("preview.callout.road_finder.intersection.end"), compass: bearing)
                
                guard let layers = LayeredSound(glyph, name) else {
                    return []
                }
                
                return [layers]
            }
            
            return [roadEndCallout, distanceCallout]
        } else {
            let name = endpoint.localizedName
            let intersectionCallout = GenericCallout(.preview, description: "street found") { (_, _, _) in
                let glyph = GlyphSound(.streetFound, compass: bearing)
                let name = TTSSound(GDLocalizedString("preview.callout.road_finder.intersection", name), compass: bearing)
                
                guard let layers = LayeredSound(glyph, name) else {
                    return []
                }
                
                return [layers]
            }
            
            return [intersectionCallout, distanceCallout]
        }
    }
    
    func makeCalloutsForSelectedEvent(from previousEdgeData: RoadAdjacentDataView) -> [CalloutProtocol] {
        // If we are leaving a roundabout, make that clear
        if previousEdgeData.style == .roundabout && self.style != .roundabout {
            return [StringCallout(.preview, GDLocalizedString("preview.callout.turn.roundabout", self.direction.localizedRoadName))]
        }
        
        // Calculate the bearing between the user's previously selected edge
        // and the newly selected edge
        // This will indicate whether the user is turning right or left
        let bearing = previousEdgeData.direction.bearing.bearing(to: direction.bearing)
        let direction = Direction(from: bearing)
        
        switch direction {
        case .left, .aheadLeft, .behindLeft:
            return [StringCallout(.preview, GDLocalizedString("preview.callout.turn.left", self.direction.localizedRoadName))]
        case .right, .aheadRight, .behindRight:
            return [StringCallout(.preview, GDLocalizedString("preview.callout.turn.right", self.direction.localizedRoadName))]
        case .ahead:
            return [StringCallout(.preview, GDLocalizedString("preview.callout.turn.continue", self.direction.localizedRoadName))]
        default:
            return []
        }
    }
}

// MARK: Static Initialization Methods

extension RoadAdjacentDataView {
    private static func buildAsync(intersectionSearchResult result: IntersectionSearchResult,
                                   from: RoadAdjacentDataView? = nil) async -> RoadAdjacentDataView {
        let walkingPathToIntersection = GeometryUtils.interpolateToEqualDistance(coordinates: result.coordinatesToIntersection,
                                                                                 distance: CLLocationDistance.averageWalkingSpeed)
        let resolutions = await validAdjacentMarkerResolutionsAlongPath(walkingPathToIntersection, from: from)

        return RoadAdjacentDataView(intersectionSearchResult: result,
                                    adjacentMarkers: resolutions.map(\.marker),
                                    adjacentCalloutData: resolutions.map(\.calloutData),
                                    from: from)
    }

    
    /// Returns the adjacent intersections to a given root intersections.
    ///
    /// - Parameters:
    ///   - intersection: The root intersection to search from.
    /// - Returns: The adjacent intersections to a given root intersections, as `RoadAdjacentDataView` objects.
    static func makeAsync(for root: Intersection, from: RoadAdjacentDataView? = nil) async -> [RoadAdjacentDataView] {
        var adjacent: [RoadAdjacentDataView] = []

        for road in root.distinctRoads {
            let adjacentIntersections = await RoadAdjacentDataView.adjacentIntersectionsAsync(at: root, onRoad: road, from: from)

            for adjacentIntersection in adjacentIntersections {
                guard !adjacent.contains(where: {
                    $0.endpoint == adjacentIntersection.endpoint && $0.direction.bearing == adjacentIntersection.direction.bearing
                }) else {
                    continue
                }

                adjacent.append(adjacentIntersection)
            }
        }

        return adjacent
    }
    
    private static func adjacentIntersectionsAsync(at intersection: Intersection,
                                                   onRoad road: Road,
                                                   from: RoadAdjacentDataView? = nil) async -> [RoadAdjacentDataView] {
        let secondaryRoadsContext: SecondaryRoadsContext = SettingsContext.shared.previewIntersectionsIncludeUnnamedRoads ? .standard : .strict

        guard let intersectionFinder = IntersectionFinder(rootCoordinate: intersection.coordinate,
                                                          road: road,
                                                          preferMainIntersections: true,
                                                          secondaryRoadsContext: secondaryRoadsContext) else { return [] }

        let closestIntersections = intersectionFinder.closestIntersections()
        var adjacentDataViews: [RoadAdjacentDataView] = []

        if let leading = closestIntersections.leading {
            adjacentDataViews.append(await RoadAdjacentDataView.buildAsync(intersectionSearchResult: leading, from: from))
        }

        if let trailing = closestIntersections.trailing {
            adjacentDataViews.append(await RoadAdjacentDataView.buildAsync(intersectionSearchResult: trailing, from: from))
        }

        return adjacentDataViews
    }
    
    private static func markersAlongPathAsync(_ coordinates: [CLLocationCoordinate2D]) async -> [AdjacentMarkerResolution] {
        var markers: [AdjacentMarkerResolution] = []
        let updateFilter = LocationUpdateFilter(minTime: 0.0, minDistance: 5.0)
        let graph = AppContext.shared.dataServices.spatialGraphRead

        for coordinate in coordinates {
            let location = CLLocation(coordinate)

            guard updateFilter.shouldUpdate(location: location) else {
                continue
            }

            let markersAtCoordinate = await graph.markersNear(coordinate,
                                                              range: CalloutRangeContext.streetPreview.searchDistance)

            let dataServices = AppContext.shared.dataServices

            for marker in markersAtCoordinate {
                guard !markers.contains(where: { $0.marker.id == marker.id }) else {
                    continue
                }

                let poi = await marker.resolvedPOI(using: dataServices) ?? GenericLocation(ref: marker)
                let distance = poi.distanceToClosestLocation(from: location)
                let category = SuperCategory(rawValue: poi.superCategory) ?? SuperCategory.undefined
                let triggerRange = category.triggerRange(context: CalloutRangeContext.streetPreview)

                guard distance <= triggerRange else {
                    continue
                }

                markers.append(
                    AdjacentMarkerResolution(
                        marker: marker,
                        calloutData: AdjacentMarkerCalloutData(id: marker.id,
                                                               name: marker.nickname ?? poi.localizedName,
                                                               superCategory: poi.superCategory)
                    )
                )
            }
        }

        return markers
    }

    private static func validAdjacentMarkerResolutionsAlongPath(_ coordinates: [CLLocationCoordinate2D],
                                                                from: RoadAdjacentDataView? = nil) async -> [AdjacentMarkerResolution] {
        let allMarkers = await RoadAdjacentDataView.markersAlongPathAsync(coordinates)

        guard !allMarkers.isEmpty else {
            return []
        }

        guard let from = from else {
            return allMarkers
        }

        var validMarkers: [AdjacentMarkerResolution] = []
        let endpointLocation = from.endpoint.coordinate

        for marker in allMarkers {
            if let prevCalloutLocation = from.adjacentCalloutLocationsHistory[marker.marker.id] {
                guard endpointLocation.ssGeoCoordinate.distance(to: prevCalloutLocation.ssGeoCoordinate) > RoadAdjacentDataView.adjacentCalloutThreshold else {
                    continue
                }
            }

            validMarkers.append(marker)
        }

        return validMarkers
    }
    
    /// Returns a marker callout history based on new found markers and marker callout history.
    private static func updatedMarkerHistory(newMarkers: [ReferenceEntity],
                                             targetLocation: CLLocationCoordinate2D,
                                             from: RoadAdjacentDataView? = nil) -> [ReferenceEntityID: CLLocationCoordinate2D] {
        var updatedHistory: [ReferenceEntityID: CLLocationCoordinate2D] = [:]
        
        // Add marker from previous history if needed
        if let from = from {
            // The previous endpoint location (which is the current origin position)
            let endpointLocation = from.endpoint.coordinate
            
            // Only add markers that are still in proximity to current history
            for (markerId, coordinate) in from.adjacentCalloutLocationsHistory {
                guard coordinate.ssGeoCoordinate.distance(to: endpointLocation.ssGeoCoordinate) < RoadAdjacentDataView.adjacentCalloutThreshold else {
                    // The adjacent is outside the threshold, i.e., expired.
                    continue
                }
                
                updatedHistory[markerId] = coordinate
            }
        }
        
        // Add new markers
        for marker in newMarkers {
            updatedHistory[marker.id] = targetLocation
        }
        
        return updatedHistory
    }
    
}
