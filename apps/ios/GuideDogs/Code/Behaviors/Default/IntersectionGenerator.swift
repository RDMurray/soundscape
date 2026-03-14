//
//  IntersectionGenerator.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Combine
import CoreLocation
import SSLanguage
import SSDataDomain
import SSGeo
import SoundscapeIOSRealm

// MARK: Events

@MainActor
class IntersectionArrivalEvent: StateChangedEvent {
    let intersection: Intersection
    var key: String {
        intersection.key
    }
    let isRoundabout: Bool
    let heading: CLLocationDirection

    init(_ intersection: Intersection, isRoundabout: Bool, heading: CLLocationDirection) {
        self.intersection = intersection
        self.isRoundabout = isRoundabout
        self.heading = heading
    }
}

class IntersectionDepartureEvent: StateChangedEvent {
    let geocodedLocation: ReverseGeocoderResult
    
    init(_ geocodedLocation: ReverseGeocoderResult) {
        self.geocodedLocation = geocodedLocation
    }
}

// MARK: Notifications

extension Notification.Name {
    static let intersectionArrival = Notification.Name("GDAIntersectionArrival")
    static let intersectionDeparture = Notification.Name("GDAIntersectionDeparture")
}

private enum IntersectionGeneratorRoadDirectionSort {
    static func clockwise(_ lhs: RoadDirection, _ rhs: RoadDirection) -> Bool {
        clockwiseSortOrder(for: lhs.direction) < clockwiseSortOrder(for: rhs.direction)
    }

    private static func clockwiseSortOrder(for direction: Direction) -> Int {
        switch direction {
        case .behind:      return 0
        case .behindLeft:  return 1
        case .left:        return 2
        case .aheadLeft:   return 3
        case .ahead:       return 4
        case .aheadRight:  return 5
        case .right:       return 6
        case .behindRight: return 7
        case .unknown:     return 8
        }
    }
}

@MainActor
private enum IntersectionGeneratorRoadGeometry {
    static func bearing(for road: Road,
                        reversedDirection: Bool = false,
                        maxRoadDistance: CLLocationDistance = SSGeoPath.maxDistanceForBearingCalculation) -> CLLocationDirection? {
        guard let coordinates = road.coordinates, !coordinates.isEmpty else {
            return nil
        }

        let path = reversedDirection ? Array(coordinates.reversed()) : coordinates
        return SSGeoPath.pathBearing(for: path.map(\.ssGeoCoordinate), maxDistance: maxRoadDistance)
    }
}

@MainActor
enum IntersectionGeneratorRuntime {
    static func audioOutputType() -> String {
        BehaviorRuntimeProviderRegistry.providers.behaviorAudioOutputType()
    }
}

@MainActor
class IntersectionGenerator: AutomaticGenerator, BehaviorEventStreamSubscribing {
    
    // MARK: - Constants
    
    /// The distance (in meters) in which we callout intersections.
    static let arrivalDistance = CLLocationDistance(35.0)
    
    /// The distance (in meters) in which we callout an intersection departure.
    static let departureDistance = CLLocationDistance(20.0)

    /// The time interval (in seconds) after a callout to invoke it again if needed
    static let timeoutBetweenSameCallout = TimeInterval(30.0)
    
    // MARK: - Notification Keys
    
    struct Keys {
        static let intersectionKey = "GDAIntersectionKey"
    }
    
    // MARK: - Events
    
    private var eventTypes: [StateChangedEvent.Type] = [
        LocationUpdatedEvent.self,
        IntersectionArrivalEvent.self,
        IntersectionDepartureEvent.self,
        GPXSimulationStartedEvent.self
    ]
    
    // MARK: - Update Filter
    
    private static let refreshDistance: CLLocationDistance = 5.0
    private static let refreshInterval: TimeInterval = 5.0
    private let updateFilter = LocationUpdateFilter(minTime: refreshInterval, minDistance: refreshDistance)
    
    /// Indicates if this automatic callout generator is allowed to interrupt other callouts
    /// that are already playing when it generates callouts. This should be used for
    /// automatic callout generators related to safety or critical information.
    var canInterrupt: Bool = true
    
    private unowned let owner: SoundscapeBehavior
    private unowned let geoManager: GeolocationManagerProtocol
    private unowned let motionActivity: MotionActivityProtocol
    private unowned let spatialDataContext: SpatialDataProtocol
    private unowned let reverseGeocoder: ReverseGeocoder
    
    private let heading: Heading
    private var localCalloutHistory: [String: Date] = [:]
    private var currentRoundaboutTracker: RoundaboutTracker?
    
    private var cancellationTokens: [AnyCancellable] = []
    
    /// Tracks whether an interruption is currently taking place. Assumed to be false initially
    private var isAutomaticCalloutsInterrupted = false
    
    private var currentIntersection: Intersection?
    
    init(_ owner: SoundscapeBehavior,
         geoManager: GeolocationManagerProtocol,
         motionActivity: MotionActivityProtocol,
         data: SpatialDataProtocol,
         geocoder: ReverseGeocoder) {
        self.owner = owner
        self.geoManager = geoManager
        self.motionActivity = motionActivity
        heading = geoManager.heading(orderedBy: [.course])
        spatialDataContext = data
        reverseGeocoder = geocoder
        
        cancellationTokens.append(NotificationCenter.default.publisher(for: .automaticCalloutsDidChangeWithAudioState).sink { [weak self] _ in
            self?.isAutomaticCalloutsInterrupted = SettingsContext.shared.automaticCalloutsEnabled == false
        })
    }
    
    deinit {
        cancellationTokens.forEach { $0.cancel() }
        cancellationTokens.removeAll()
    }

    func startEventStreamSubscriptions(userInitiatedEvents: AsyncStream<UserInitiatedEvent>,
                                       stateChangedEvents: AsyncStream<StateChangedEvent>,
                                       delegateProvider: @escaping @MainActor () -> BehaviorDelegate?) -> [Task<Void, Never>] {
        let task = Task { @MainActor in
            for await event in stateChangedEvents {
                switch event {
                case is GPXSimulationStartedEvent:
                    reset()

                default:
                    break
                }
            }
        }

        return [task]
    }
    
    func respondsTo(_ event: StateChangedEvent) -> Bool {
        return eventTypes.contains { $0 == type(of: event) }
    }
    
    func handle(event: StateChangedEvent, verbosity: Verbosity) -> HandledEventAction? {
        switch event {
        case let event as LocationUpdatedEvent:
            locationUpdated(event)
            return .noAction

        case let event as IntersectionArrivalEvent:
            let callout = IntersectionCallout(.intersection, event.intersection, event.isRoundabout, event.heading)
            
            GDATelemetry.track("callout", with: ["context": "intersection.arrival",
                                                 "type": callout.logCategory,
                                                 "activity": motionActivity.currentActivity.rawValue,
                                                 "audio.output": IntersectionGeneratorRuntime.audioOutputType()])
            
            return .playCallouts(CalloutGroup([callout], action: .interruptAndClear, logContext: "intersections"))
            
        case let event as IntersectionDepartureEvent:
            let callout = event.geocodedLocation.buildCallout(origin: .intersection, sound: true, useClosestRoadIfAvailable: true)
            return .playCallouts(CalloutGroup([callout], action: .enqueue, logContext: "intersections"))
            
        default:
            return nil
        }
    }
    
    private func locationUpdated(_ event: LocationUpdatedEvent) {
        // Check if we can call out intersections
        guard let heading = heading.value else {
            clearCurrentData()
            return
        }
        
        checkIntersectionDeparture(event.location)
        
        guard isAutomaticCalloutsInterrupted == false else {
            // Do not clear intersection data
            // If the audio engine is disabled for an interruption, we want
            // to resume intersection callouts as expected after the interruption
            return
        }

        guard SettingsContext.shared.automaticCalloutsEnabled else {
            clearCurrentData()
            return
        }
        
        guard SettingsContext.shared.intersectionSenseEnabled else {
            clearCurrentData()
            return
        }

        // We don't callout intersections when a user is in a vehicle
        guard !motionActivity.isInVehicle else {
            clearCurrentData()
            return
        }
        
        guard updateFilter.shouldUpdate(location: event.location) else { return }
       
        guard let dataView = spatialDataContext.getDataView(for: event.location, searchDistance: IntersectionGenerator.arrivalDistance * 2) else {
            clearCurrentData()
            return
        }

        pruneCalloutHistory()
        
        let intersections = Intersection.filter(intersections: dataView.intersections,
                                                for: event.location,
                                                direction: heading,
                                                maxDistance: IntersectionGenerator.arrivalDistance,
                                                secondaryRoadsContext: AppContext.secondaryRoadsContext)
        
        handleNearbyIntersections(intersections, event.location)
    }
    
    private func checkIntersectionDeparture(_ location: CLLocation) {
        guard let currentIntersection = currentIntersection else {
            return
        }
        
        // Check that the user is traveling away from the current (last) intersection
        guard !location.isTraveling(towards: currentIntersection.location.coordinate, angularWindowRange: 180.0) else {
            return
        }
        
        // Check that the user has left the intersection's proximity
        let distance = currentIntersection.coordinate.ssGeoCoordinate.distance(to: location.coordinate.ssGeoCoordinate)
        guard distance > IntersectionGenerator.departureDistance else {
            return
        }
        
        GDLogIntersectionInfo("Distance to last called out intersection: \(String(format: "%.2f", distance))m")

        NotificationCenter.default.post(name: NSNotification.Name.intersectionDeparture,
                                        object: self,
                                        userInfo: [IntersectionGenerator.Keys.intersectionKey: currentIntersection.key])
        
        // We departed the intersection
        clearCurrentIntersection()
        
        guard SettingsContext.shared.automaticCalloutsEnabled else {
            GDLogIntersectionError("Skipping intersection departure... All callouts are disabled")
            return
        }
        
        guard SettingsContext.shared.intersectionSenseEnabled else {
            GDLogIntersectionError("Skipping intersection departure... Intersection callouts are disabled")
            return
        }
        
        guard let result = reverseGeocoder.reverseGeocode(location) else {
            return
        }
        
        GDLogIntersectionInfo("Generating intersection departure event")
        
        owner.delegate?.process(IntersectionDepartureEvent(result))
    }
    
    /// We currently support only one primary intersection. When we finish the callout for the
    /// intersection or the user has left it's proximity, we search for the next nearest one.
    private func handleNearbyIntersections(_ intersections: [Intersection], _ location: CLLocation) {
        // If no intersections in proximity
        guard let closestIntersection = intersections.first else {
            // No nearby intersections, only update the filter
            updateFilter.update(location: location)
            return
        }
        
        // If the current intersection is still in proximity, we don't callout a new one.
        if let currentIntersection = currentIntersection, intersections.contains(currentIntersection) {
            // Still in proximity to current intersection, only update the filter
            updateFilter.update(location: location)
            GDLogIntersectionWarn("Still in proximity with the current intersection")
            return
        }
        
        let intersection = Intersection.similarIntersectionWithMaxRoads(intersection: closestIntersection,
                                                                        intersections: intersections)
        
        // We are going to do the callout, so update the filter
        updateFilter.update(location: location)
        
        guard let heading = heading.value else {
            GDLogIntersectionWarn("Heading not valid")
            return
        }
        
        // If we reached an intersection that is not part of the current roundabout, clear the roundabout
        if let currentRoundaboutTracker = currentRoundaboutTracker,
           !currentRoundaboutTracker.contains(intersection) {
            clearCurrentRoundabout()
        }
        
        var isRoundabout = false
        
        // Check if the intersection should be announced as a roundabout
        // Note: We treat large roundabouts as intersection
        if currentRoundaboutTracker == nil,
           let roundabout = intersection.roundaboutPresentation,
           let tracker = intersection.roundaboutTracker,
           !roundabout.isLarge {
            isRoundabout = true
            currentRoundaboutTracker = tracker
        } else {
            guard let roadDirections = intersection.directions(relativeTo: heading), roadDirections.count > 0 else {
                GDLogIntersectionWarn("No road directions")
                return
            }
            
            let distinctRoadNames = roadDirections.map { $0.road.localizedName }.dropDuplicates()
            guard distinctRoadNames.count > 1 else {
                GDLogIntersectionWarn("Intersection is a road intersecting with itself.")
                return
            }
        }
 
        GDLogIntersectionInfo("Calling out intersection: \"\(intersection.localizedName)\", " +
            "distance: \(String(format: "%.2f", location.coordinate.ssGeoCoordinate.distance(to: intersection.coordinate.ssGeoCoordinate)))m, " +
            "bearing: \(String(format: "%.2f", location.bearing(to: intersection.location)))°, " +
            "presentationHeading: \(String(format: "%.2f", geoManager.presentationHeading.value ?? -1.0))°, " +
            "collectionHeading: \(String(format: "%.2f", geoManager.collectionHeading.value ?? -1.0))°, " +
            "id: \(intersection.key)")

        currentIntersection = intersection
        
        // Add to callout history
        localCalloutHistory[intersection.key] = Date()
        
        NotificationCenter.default.post(name: NSNotification.Name.intersectionArrival,
                                        object: self,
                                        userInfo: [IntersectionGenerator.Keys.intersectionKey: intersection.key])
        
        owner.delegate?.process(IntersectionArrivalEvent(intersection, isRoundabout: isRoundabout, heading: heading))
    }
    
    private func hasCalledOut(_ intersection: Intersection, within timeInterval: TimeInterval) -> Bool {
        for (key, date) in localCalloutHistory {
            if intersection.key == key && date > Date().addingTimeInterval(-timeInterval) {
                return true
            }
        }
        
        return false
    }
    
    /// Remove callout history items that expired
    private func pruneCalloutHistory() {
        guard !localCalloutHistory.isEmpty else { return }
        
        let now = Date()
        localCalloutHistory = localCalloutHistory.filter { (_, date) -> Bool in
            return now < date.addingTimeInterval(IntersectionGenerator.timeoutBetweenSameCallout)
        }
    }
    
    /// Release the nearest intersecion
    private func clearCurrentData() {
        clearCurrentIntersection()
        clearCurrentRoundabout()
    }
    
    /// Release the nearest intersecion
    private func clearCurrentIntersection() {
        currentIntersection = nil
    }
    
    /// Release the roundabout intersecion
    private func clearCurrentRoundabout() {
        currentRoundaboutTracker = nil
    }
    
    func reset() {
        clearCurrentData()
        localCalloutHistory.removeAll()
    }
    
    /// Can be called by other `AutomaticGenerator`'s to signal that they have already generated
    /// a callout for a particular entity so no additional callouts should be generated.
    ///
    /// - Parameter id: ID/Key of the entity that was called out
    func cancelCalloutsForEntity(id: String) {
        // No-op currently
    }
}

@MainActor
extension Intersection {
    func localizedName(excluding excludedRoadName: String? = nil) -> String {
        var localizedRoadNames = roads
            .map(\.localizedName)
            .filter { !$0.isEmpty }
            .dropDuplicates()

        if let excludedRoadName {
            let excluded = localizedRoadNames.filter { $0 != excludedRoadName }
            if !excluded.isEmpty {
                localizedRoadNames = excluded
            }
        }

        guard !localizedRoadNames.isEmpty else {
            return GDLocalizedString("osm.tag.intersection")
        }

        let listFormatter = ListFormatter()
        listFormatter.locale = LocalizationContext.currentAppLocale

        return listFormatter.string(from: localizedRoadNames) ?? GDLocalizedString("osm.tag.intersection")
    }

    func isMainIntersection(context: SecondaryRoadsContext = .standard) -> Bool {
        containAtLeastTwoDistinctMainRoads(context: context)
            || isMainIntersectionWithAClose(context: context)
            || isMainIntersectionOnRoundabout(context: context)
            || containRoadChangeToDifferentType()
            || isTIntersectionWithSameRoad()
    }

    /// Determines if this intersection is a main intersection with a close (a single circular road segment).
    func isMainIntersectionWithAClose(context: SecondaryRoadsContext = .standard) -> Bool {
        let mainRoads = roads.filter { $0.isMainRoad(context: context) }

        guard Set(mainRoads.map(\.key)).count > 1 else {
            return false
        }

        return mainRoads.contains(where: { SSGeoPath.pathIsCircular(($0.coordinates ?? []).map(\.ssGeoCoordinate)) })
    }

    static func filter(
        intersections: [Intersection],
        for location: CLLocation,
        direction: CLLocationDirection?,
        directionalFieldOfViewAngle: CLLocationDirection = 60.0,
        maxDistance: CLLocationDistance?,
        includingRoadName roadName: String? = nil,
        secondaryRoadsContext: SecondaryRoadsContext = .standard
    ) -> [Intersection] {
        guard !intersections.isEmpty else {
            return []
        }

        if let direction, !direction.isValid {
            GDLogIntersectionError("Could not respect filter direction (direction is invalid)")
            return []
        }

        return intersections
            .map { intersection in
                (
                    intersection: intersection,
                    distance: SSGeoMath.distanceMeters(
                        from: intersection.coordinate.ssGeoCoordinate,
                        to: location.coordinate.ssGeoCoordinate
                    )
                )
            }
            .filter { item in
                if let maxDistance, maxDistance > 0, item.distance > maxDistance {
                    return false
                }

                if let direction {
                    let bearingToIntersection = location.coordinate.bearing(to: item.intersection.coordinate)

                    guard let directionRange = DirectionRange(
                        direction: bearingToIntersection,
                        windowRange: directionalFieldOfViewAngle
                    ) else {
                        return false
                    }

                    guard directionRange.contains(direction) else {
                        return false
                    }
                }

                if let roadName {
                    guard item.intersection.roads.contains(where: { $0.localizedName == roadName }) else {
                        return false
                    }
                }

                return item.intersection.isMainIntersection(context: secondaryRoadsContext)
            }
            .sorted { $0.distance < $1.distance }
            .map(\.intersection)
    }

    static func findClosest(intersections: [Intersection], location: CLLocation) -> Intersection? {
        var closest: Intersection?
        var minimumDistance = CLLocationDistance.greatestFiniteMagnitude

        for intersection in intersections {
            let currentDistance = SSGeoMath.distanceMeters(
                from: intersection.coordinate.ssGeoCoordinate,
                to: location.coordinate.ssGeoCoordinate
            )
            if currentDistance < minimumDistance {
                closest = intersection
                minimumDistance = currentDistance
            }
        }

        return closest
    }

    static func similarIntersectionWithMaxRoads(intersection: Intersection, intersections: [Intersection]) -> Intersection {
        guard intersections.count > 1 else {
            return intersection
        }

        let similarIntersections = intersections.filter { $0.coordinate == intersection.coordinate }
        guard similarIntersections.count > 1 else {
            return intersection
        }

        GDLogIntersectionWarn("Intersection is represented with multiple objects (\(similarIntersections.count))")
        similarIntersections.forEach { intersection in
            GDLogIntersectionWarn("Intersection ID \(intersection.key)")
        }

        guard let intersectionWithMostRoads = similarIntersections.max(by: {
            $0.roads.count < $1.roads.count
        }) else {
            return intersection
        }

        if intersection.key != intersectionWithMostRoads.key {
            GDATelemetry.track(
                "intersection.warning.multiple_objects",
                with: ["count": String(similarIntersections.count)]
            )
        }

        return intersectionWithMostRoads
    }

    func directions(relativeTo heading: CLLocationDirection) -> [RoadDirection]? {
        guard !roads.isEmpty else {
            return nil
        }

        var allDirections: [RoadDirection] = []

        for road in roads {
            guard let roadDirections = self.directions(for: road, relativeTo: heading), !roadDirections.isEmpty else {
                GDLogIntersectionWarn("A road direction could not be computed for road with ID: \(road.key)")
                continue
            }

            for direction in roadDirections {
                guard allDirections.firstIndex(where: {
                    $0.direction == direction.direction && $0.road.name == direction.road.name
                }) == nil else {
                    GDLogIntersectionWarn(
                        "A road direction has been detected twice, excluding: (\(direction.road.name), \(direction.direction))."
                    )
                    continue
                }

                allDirections.append(direction)
            }
        }

        return allDirections.sorted(by: IntersectionGeneratorRoadDirectionSort.clockwise)
    }

    private func containAtLeastTwoDistinctMainRoads(context: SecondaryRoadsContext = .standard) -> Bool {
        Set(roads.filter { $0.isMainRoad(context: context) }.map(\.localizedName)).count >= 2
    }

    private func isMainIntersectionOnRoundabout(context: SecondaryRoadsContext = .standard) -> Bool {
        guard roundabout != nil else {
            return false
        }

        return roads.contains { $0.isMainRoad(context: context) }
    }

    private func containRoadChangeToDifferentType() -> Bool {
        let namedRoads = roads.filter { !$0.name.isEmpty }

        return namedRoads.contains { road in
            namedRoads.contains(where: { $0.key != road.key && $0.name == road.name && $0.type != road.type })
        }
    }

    private func isTIntersectionWithSameRoad() -> Bool {
        let intersectionCoordinate = coordinate

        return roads.contains { road in
            guard let roadCoordinates = road.coordinates else {
                return false
            }

            guard intersectionCoordinate == roadCoordinates.first || intersectionCoordinate == roadCoordinates.last else {
                return false
            }

            return roads.contains { otherRoad in
                guard otherRoad.key != road.key && otherRoad.name == road.name else {
                    return false
                }

                guard let otherRoadCoordinates = otherRoad.coordinates else {
                    return false
                }

                return intersectionCoordinate != otherRoadCoordinates.first
                    && intersectionCoordinate != otherRoadCoordinates.last
            }
        }
    }

    private func directions(for road: Road, relativeTo heading: CLLocationDirection) -> [RoadDirection]? {
        guard let roadCoordinates = road.coordinates, roadCoordinates.count > 1 else {
            GDLogIntersectionInfo("Road coordinates not valid for road: \(road.name)")
            return nil
        }

        let intersectionCoordinate = coordinate

        if intersectionCoordinate == roadCoordinates.first {
            guard let bearing = IntersectionGeneratorRoadGeometry.bearing(for: road) else {
                return nil
            }

            let direction = Direction(from: heading, to: bearing, type: .leftRight)
            return [RoadDirection(road, bearing, direction)]
        } else if intersectionCoordinate == roadCoordinates.last {
            guard let bearing = IntersectionGeneratorRoadGeometry.bearing(for: road, reversedDirection: true) else {
                return nil
            }

            let direction = Direction(from: heading, to: bearing, type: .leftRight)
            return [RoadDirection(road, bearing, direction)]
        } else {
            guard let intersectionCoordinateIndex = roadCoordinates.firstIndex(of: intersectionCoordinate) else {
                GDLogIntersectionInfo("Could not find an intersection coordinate for road: \(road.name)")
                return nil
            }

            let path1 = Array(roadCoordinates[intersectionCoordinateIndex...])
            let path2 = Array(roadCoordinates[...intersectionCoordinateIndex].reversed())

            var directions: [RoadDirection] = []

            if let path1Bearing = SSGeoPath.pathBearing(
                for: path1.map(\.ssGeoCoordinate),
                maxDistance: SSGeoPath.maxDistanceForBearingCalculation
            ) {
                let direction = Direction(from: heading, to: path1Bearing, type: .leftRight)
                directions.append(RoadDirection(road, path1Bearing, direction))
            }

            if let path2Bearing = SSGeoPath.pathBearing(
                for: path2.map(\.ssGeoCoordinate),
                maxDistance: SSGeoPath.maxDistanceForBearingCalculation
            ) {
                let direction = Direction(from: heading, to: path2Bearing, type: .leftRight)
                directions.append(RoadDirection(road, path2Bearing, direction))
            }

            return directions
        }
    }
}
