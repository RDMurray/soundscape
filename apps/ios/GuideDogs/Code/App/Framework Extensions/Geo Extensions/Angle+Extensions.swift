//
//  Angle+Extensions.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation
import SSGeo

/// An interval from a direction lower bound up to, and including, an upper bound.
struct DirectionRange {
    let start: CLLocationDirection
    let end: CLLocationDirection

    init?(start: CLLocationDirection, end: CLLocationDirection) {
        guard start >= 0, start <= 360, end >= 0, end <= 360 else {
            return nil
        }

        self.start = start
        self.end = end
    }

    init?(direction: CLLocationDirection, windowRange: Double) {
        self.init(start: direction.add(degrees: -(windowRange / 2)),
                  end: direction.add(degrees: windowRange / 2))
    }

    func contains(_ direction: CLLocationDirection) -> Bool {
        if end > start {
            return direction >= start && direction <= end
        }

        return direction >= start || direction <= end
    }
}

extension CLLocationSpeed {
    static let averageWalkingSpeed: CLLocationSpeed = 1.4
}

extension Double {
    var degreesToRadians: Double {
        convert(from: .degrees, to: .radians)
    }

    var radiansToDegrees: Double {
        convert(from: .radians, to: .degrees)
    }

    private func convert(from: UnitAngle, to: UnitAngle) -> Double {
        Measurement(value: self, unit: from).converted(to: to).value
    }
}

extension CLLocationDirection {
    static let north: CLLocationDirection = 0.0
    static let east: CLLocationDirection = 90.0
    static let south: CLLocationDirection = 180.0
    static let west: CLLocationDirection = 270.0

    static let ahead: CLLocationDirection = 0.0
    static let right: CLLocationDirection = 90.0
    static let behind: CLLocationDirection = 180.0
    static let left: CLLocationDirection = 270.0

    var isValid: Bool {
        self >= 0
    }
}

extension CLLocationCoordinate2D: @retroactive Equatable {
    public static func == (lhs: CLLocationCoordinate2D, rhs: CLLocationCoordinate2D) -> Bool {
        fabs(lhs.latitude - rhs.latitude) <= 0.0000009
            && fabs(lhs.longitude - rhs.longitude) <= 0.0000009
    }
}

extension CLLocationCoordinate2D: @retroactive CustomStringConvertible {
    public var description: String {
        "(\(latitude), \(longitude))"
    }
}

extension CLLocationCoordinate2D {
    var isValidLocationCoordinate: Bool {
        CLLocationCoordinate2DIsValid(self)
            && !approximatelyEquals(CLLocationCoordinate2D(latitude: 0.0, longitude: 0.0))
    }

    nonisolated func bearing(to coordinate: CLLocationCoordinate2D) -> CLLocationDirection {
        guard isValidLocationCoordinate, coordinate.isValidLocationCoordinate else {
            return -1
        }

        guard !approximatelyEquals(coordinate) else {
            return 0
        }

        return SSGeoMath.initialBearingDegrees(
            from: SSGeoCoordinate(latitude: latitude, longitude: longitude),
            to: SSGeoCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
        )
    }

    nonisolated func destination(distance: CLLocationDistance, bearing: CLLocationDirection) -> CLLocationCoordinate2D {
        let destination = SSGeoCoordinate(latitude: latitude, longitude: longitude)
            .destination(distanceMeters: distance, initialBearingDegrees: bearing)
        return CLLocationCoordinate2D(latitude: destination.latitude, longitude: destination.longitude)
    }

    nonisolated func approximatelyEquals(_ coordinate: CLLocationCoordinate2D,
                                         threshold: CLLocationDegrees = 0.0000009) -> Bool {
        fabs(latitude - coordinate.latitude) <= threshold
            && fabs(longitude - coordinate.longitude) <= threshold
    }
}

extension CLLocation {
    func bearing(to location: CLLocation) -> CLLocationDirection {
        coordinate.bearing(to: location.coordinate)
    }

    func isTraveling(towards coordinate: CLLocationCoordinate2D, angularWindowRange: Double) -> Bool {
        guard course >= 0 && angularWindowRange >= 0 else {
            return false
        }

        let bearingToCoordinate = self.coordinate.bearing(to: coordinate)
        guard let directionRange = DirectionRange(direction: bearingToCoordinate,
                                                  windowRange: angularWindowRange) else {
            return false
        }

        return directionRange.contains(course)
    }
}

extension CLLocationDirection {
    func bearing(to direction: CLLocationDirection) -> CLLocationDirection {
        direction.add(degrees: -self)
    }

    func add(degrees: Double) -> CLLocationDirection {
        fmod(self + degrees + 360.0, 360.0)
    }
}
