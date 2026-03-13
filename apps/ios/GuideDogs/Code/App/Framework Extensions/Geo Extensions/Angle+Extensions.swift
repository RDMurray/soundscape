//
//  Angle+Extensions.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation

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
