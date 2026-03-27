// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSData

extension Address: SelectablePOI {
    var centroidCoordinate: SSGeoCoordinate {
        SSGeoCoordinate(latitude: centroidLatitude, longitude: centroidLongitude)
    }

    var localizedName: String {
        name
    }

    var superCategory: String {
        SuperCategory.places.rawValue
    }

    private var geoCoordinate: SSGeoCoordinate {
        SSGeoCoordinate(latitude: latitude, longitude: longitude)
    }

    func contains(location: SSGeoCoordinate) -> Bool {
        latitude == location.latitude && longitude == location.longitude
    }

    func closestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> SSGeoLocation {
        SSGeoLocation(coordinate: geoCoordinate)
    }

    func distanceToClosestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> Double {
        SSGeoMath.distanceMeters(from: geoCoordinate, to: location.coordinate)
    }

    func bearingToClosestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> Double {
        SSGeoMath.initialBearingDegrees(from: location.coordinate, to: geoCoordinate)
    }
}

public extension POI {
    var isAddress: Bool {
        self is Address
    }
}

extension GDASpatialDataResultEntity: Path {}

extension GDASpatialDataResultEntity: POITrackingMetadata {
    public var isGenericTrackingPOI: Bool {
        isGenericPOI
    }

    public var trackingIdentifier: String {
        isGenericPOI ? localizedName : key
    }
}

@MainActor
extension GDASpatialDataResultEntity: SelectablePOI {
    public var centroidCoordinate: SSGeoCoordinate {
        SSGeoCoordinate(latitude: centroidLatitude, longitude: centroidLongitude)
    }

    public func contains(location: SSGeoCoordinate) -> Bool {
        geoCoordinate == location
    }

    public func closestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> SSGeoLocation {
        let clLocation = location.clLocation

        if useEntranceIfAvailable, let closestEntrance = closestEntrance(from: clLocation) {
            return closestEntrance.closestLocation(from: location, useEntranceIfAvailable: false)
        }

        if let closestEdge = closestEdge(from: clLocation) {
            return closestEdge.ssGeoLocation
        }

        return SSGeoLocation(coordinate: geoCoordinate)
    }

    public func distanceToClosestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> Double {
        let closest = closestLocation(from: location, useEntranceIfAvailable: useEntranceIfAvailable)
        return SSGeoMath.distanceMeters(from: location.coordinate, to: closest.coordinate)
    }

    public func bearingToClosestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> Double {
        let closest = closestLocation(from: location, useEntranceIfAvailable: useEntranceIfAvailable)
        return SSGeoMath.initialBearingDegrees(from: location.coordinate, to: closest.coordinate)
    }

    private func closestEntrance(from location: CLLocation) -> POI? {
        guard let entrances else {
            return nil
        }

        var closestEntrance: POI?
        var minimumDistance = CLLocationDistanceMax

        for entrance in entrances {
            let distance = entrance.distanceToClosestLocation(from: location)

            if distance < minimumDistance {
                closestEntrance = entrance
                minimumDistance = distance
            }
        }

        return closestEntrance
    }

    func closestEdge(from location: CLLocation) -> CLLocation? {
        guard let coordinates else {
            return nil
        }

        let sourceCoordinate = location.coordinate.ssGeoCoordinate
        var closestLocationCoordinate: SSGeoCoordinate?
        var minimumDistance = CLLocationDistanceMax

        if geometryType == .lineString || geometryType == .multiPoint {
            guard let coordinates = coordinates as? SSDataContracts.GALine else {
                return nil
            }

            for coordinate in coordinates.map({ $0.toSSGeoCoordinate() }) {
                let distance = SSGeoMath.distanceMeters(from: sourceCoordinate, to: coordinate)

                if distance < minimumDistance {
                    closestLocationCoordinate = coordinate
                    minimumDistance = distance
                }
            }
        } else if geometryType == .multiLineString || geometryType == .polygon {
            guard let polygon = coordinates as? SSDataContracts.GAMultiLine else {
                return nil
            }

            if let closestEdgeCoordinate = closestCoordinate(on: polygon, to: location.coordinate) {
                closestLocationCoordinate = closestEdgeCoordinate
            }
        } else if geometryType == .multiPolygon {
            guard let polygons = coordinates as? SSDataContracts.GAMultiLineCollection else {
                return nil
            }

            for polygon in polygons {
                guard let newLocationCoordinate = closestCoordinate(on: polygon, to: location.coordinate) else {
                    continue
                }

                let distance = SSGeoMath.distanceMeters(from: sourceCoordinate, to: newLocationCoordinate)

                if distance < minimumDistance {
                    closestLocationCoordinate = newLocationCoordinate
                    minimumDistance = distance
                }
            }
        }

        return closestLocationCoordinate?.clLocation
    }

    private var nameTagLocalizationKey: String? {
        nameTag.isEmpty ? nil : "osm.tag.\(nameTag)"
    }

    public var isGenericPOI: Bool {
        !nameTag.isEmpty && name.isEmpty && ref.isEmpty
    }

    public var localizedName: String {
        localizedName(for: RealmBackendSupportRuntime.currentLocale())
    }

    private func localizedName(for locale: Locale) -> String {
        let languageCode = locale.languageCode ?? "en"
        let localizedName = name(for: languageCode)
        let localizedRef = ref.isEmpty ? nil : ref

        guard localizedName != nil || localizedRef != nil else {
            guard let nameTagLocalizationKey else {
                return ""
            }

            return RealmBackendSupportRuntime.localizedString(nameTagLocalizationKey)
        }

        if let localizedName {
            guard let tagLocalizationKey = nameTagLocalizationKey else {
                return localizedName
            }

            guard RealmBackendSupportRuntime.localizedStringExists(tagLocalizationKey) else {
                return localizedName
            }

            let localizedTagName = RealmBackendSupportRuntime.localizedString(tagLocalizationKey)
            guard !localizedName.contains(localizedTagName) else {
                return localizedName
            }

            let namedTagLocalizationKey = tagLocalizationKey + ".named"
            guard RealmBackendSupportRuntime.localizedStringExists(namedTagLocalizationKey) else {
                return localizedName
            }

            return RealmBackendSupportRuntime.localizedString(namedTagLocalizationKey, localizedName)
        }

        if let localizedRef {
            guard let tagLocalizationKey = nameTagLocalizationKey else {
                return localizedRef
            }

            guard RealmBackendSupportRuntime.localizedStringExists(tagLocalizationKey) else {
                return localizedRef
            }

            let localizedTagName = RealmBackendSupportRuntime.localizedString(tagLocalizationKey)
            guard !localizedRef.contains(localizedTagName) else {
                return localizedRef
            }

            let refedTagLocalizationKey = tagLocalizationKey + ".refed"
            guard RealmBackendSupportRuntime.localizedStringExists(refedTagLocalizationKey) else {
                return localizedRef
            }

            return RealmBackendSupportRuntime.localizedString(refedTagLocalizationKey, localizedRef)
        }

        return ""
    }

    private func name(for languageCode: String) -> String? {
        for localizedName in names where localizedName.language == languageCode {
            return localizedName.string
        }

        return name.isEmpty ? nil : name
    }

    private func closestCoordinate(on polygon: SSDataContracts.GAMultiLine, to coordinate: CLLocationCoordinate2D) -> SSGeoCoordinate? {
        let path = polygon.flatMap { $0.map { $0.toSSGeoCoordinate() } }
        guard !path.isEmpty else {
            return nil
        }

        return SSGeoMercator.closestCoordinate(to: coordinate.ssGeoCoordinate, on: path, zoom: 23)
    }
}

extension GDASpatialDataResultEntity: Road {
    public var roadType: String {
        nameTag.isEmpty ? "road" : nameTag
    }

    public var isRoundabout: Bool {
        roundabout
    }

    public var roadCoordinates: [CLLocationCoordinate2D]? {
        guard let coordinates = coordinates as? SSDataContracts.GALine else {
            return nil
        }

        return coordinates.map { $0.toSSGeoCoordinate().clCoordinate }
    }
}

@MainActor
extension GDASpatialDataResultEntity: Typeable {
    public func isOfType(_ type: PrimaryType) -> Bool {
        switch type {
        case .transit:
            return isOfType(.transitStop)
        case .food:
            return isFood()
        case .park:
            return isPark()
        case .bank:
            return isBank()
        case .grocery:
            return isGrocery()
        case .navilens:
            return isNaviLens()
        }
    }

    public func isOfType(_ type: SecondaryType) -> Bool {
        switch type {
        case .transitStop:
            return isTransitStop()
        case .food:
            return isFood()
        case .park:
            return isPark()
        case .bank:
            return isBank()
        case .grocery:
            return isGrocery()
        }
    }

    private func isTransitStop() -> Bool {
        guard let category = SuperCategory(rawValue: superCategory) else {
            return false
        }

        let localizedBusStop = RealmBackendSupportRuntime.localizedString("osm.tag.bus_stop").lowercased()
        let isTransitLocation = [.mobility, .navilens].contains(category) && localizedName.lowercased().contains(localizedBusStop)

        return isTransitLocation
    }

    private func isAnyOf(tags: [String]) -> Bool {
        tags.contains(amenity)
    }

    private func isFood() -> Bool {
        isAnyOf(tags: [
            "restaurant", "fast_food", "cafe", "bar", "ice_cream", "pub",
            "coffee_shop"
        ])
    }

    private func isPark() -> Bool {
        isAnyOf(tags: [
            "park", "garden", "green_space", "recreation_area", "playground",
            "nature_reserve", "botanical_garden", "public_garden", "field", "reserve"
        ])
    }

    private func isBank() -> Bool {
        isAnyOf(tags: ["bank", "atm"])
    }

    private func isGrocery() -> Bool {
        isAnyOf(tags: ["convenience", "supermarket"])
    }

    private func isNaviLens() -> Bool {
        superCategory == "navilens"
    }
}
