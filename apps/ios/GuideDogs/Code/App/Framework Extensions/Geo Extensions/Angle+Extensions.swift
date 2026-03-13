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
