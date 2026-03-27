//
//  IntersectionDistanceTests.swift
//  UnitTests
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import XCTest
import CoreLocation
import SoundscapeIOSData
@testable import Soundscape

@MainActor
final class IntersectionDistanceTests: XCTestCase {

    func testFindClosestReturnsNilForEmptyInput() {
        let origin = CLLocation(latitude: 47.6205, longitude: -122.3493)
        XCTAssertNil(Intersection.findClosest(intersections: [], location: origin))
    }

    func testFindClosestReturnsNearestIntersection() {
        let origin = CLLocation(latitude: 47.6205, longitude: -122.3493)

        let nearest = Intersection.synthesized(key: "nearest",
                                               coordinate: CLLocationCoordinate2D(latitude: 47.6206,
                                                                                  longitude: -122.3494),
                                               roadIDs: [])
        let farther = Intersection.synthesized(key: "farther",
                                               coordinate: CLLocationCoordinate2D(latitude: 47.6220,
                                                                                  longitude: -122.3400),
                                               roadIDs: [])

        let result = Intersection.findClosest(intersections: [farther, nearest], location: origin)
        XCTAssertEqual(result, nearest)
    }
}
