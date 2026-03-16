//
//  GDASpatialDataResultEntityDistanceTests.swift
//  UnitTests
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import XCTest
import CoreLocation
import SSDataDomain
import SSGeo
@testable import SoundscapeIOSRealm
@testable import Soundscape

@MainActor
final class GDASpatialDataResultEntityDistanceTests: XCTestCase {
    func testPOIIsGenericPOIReturnsTrueForUnnamedTaggedEntity() {
        let entity = GDASpatialDataResultEntity()
        entity.nameTag = "crossing"
        entity.name = ""
        entity.ref = ""

        XCTAssertTrue((entity as any SSDataDomain.POI).isGenericPOI)
    }

    func testPOIIsGenericPOIReturnsFalseForNamedEntity() {
        let entity = GDASpatialDataResultEntity()
        entity.nameTag = "crossing"
        entity.name = "Pine Street crossing"
        entity.ref = ""

        XCTAssertFalse((entity as any SSDataDomain.POI).isGenericPOI)
    }

    func testPOIAddressHelpersProjectAddressSemantics() throws {
        let address = Address()
        address.key = "address-key"
        address.name = "123 Example Street"
        address.addressLine = "123 Example Street, London"
        address.streetName = "Example Street"
        address.centroidLatitude = 51.5007
        address.centroidLongitude = -0.1246

        let poi = address as any SSDataDomain.POI
        let record = try XCTUnwrap(poi.addressCacheRecord)

        XCTAssertTrue(poi.isAddress)
        XCTAssertEqual(record.key, "address-key")
        XCTAssertEqual(record.name, "123 Example Street")
        XCTAssertEqual(record.estimatedAddress?.addressLine, "123 Example Street, London")
        XCTAssertEqual(record.estimatedAddress?.streetName, "Example Street")
        XCTAssertEqual(record.centroidCoordinate.latitude, 51.5007, accuracy: 1e-9)
        XCTAssertEqual(record.centroidCoordinate.longitude, -0.1246, accuracy: 1e-9)
    }

    func testClosestLocationFallsBackToEntityCoordinate() {
        let entity = GDASpatialDataResultEntity()
        entity.latitude = 47.6205
        entity.longitude = -122.3493

        let user = CLLocation(latitude: 47.6210, longitude: -122.3400)
        let closest = entity.closestLocation(from: user, useEntranceIfAvailable: false)
        let expectedCoordinate = CLLocationCoordinate2D(latitude: 47.6205, longitude: -122.3493)

        XCTAssertEqual(closest.coordinate.latitude, expectedCoordinate.latitude, accuracy: 1e-9)
        XCTAssertEqual(closest.coordinate.longitude, expectedCoordinate.longitude, accuracy: 1e-9)

        let expectedDistance = user.coordinate.ssGeoCoordinate.distance(to: expectedCoordinate.ssGeoCoordinate)
        XCTAssertEqual(
            entity.distanceToClosestLocation(from: user, useEntranceIfAvailable: false),
            expectedDistance,
            accuracy: 0.01
        )
    }

    func testClosestEdgeForLineStringUsesNearestVertex() {
        let entity = GDASpatialDataResultEntity()
        entity.coordinatesJson = """
        {"type":"LineString","coordinates":[[0.0,0.0],[1.0,0.0],[2.0,0.0]]}
        """

        let user = CLLocation(latitude: 0.2, longitude: 1.1)
        let expectedClosest = CLLocationCoordinate2D(latitude: 0.0, longitude: 1.0)

        guard let closest = entity.closestEdge(from: user) else {
            XCTFail("Expected a closest edge location")
            return
        }

        XCTAssertEqual(closest.coordinate.latitude, expectedClosest.latitude, accuracy: 1e-9)
        XCTAssertEqual(closest.coordinate.longitude, expectedClosest.longitude, accuracy: 1e-9)

        let expectedDistance = user.coordinate.ssGeoCoordinate.distance(to: expectedClosest.ssGeoCoordinate)
        XCTAssertEqual(
            entity.distanceToClosestLocation(from: user, useEntranceIfAvailable: false),
            expectedDistance,
            accuracy: 0.01
        )
    }

    func testBearingToClosestLocationMatchesCoordinateBearing() {
        let entity = GDASpatialDataResultEntity()
        entity.latitude = 47.6205
        entity.longitude = -122.2480
        let user = CLLocation(latitude: 47.6205, longitude: -122.3493)

        let expectedBearing = SSGeoMath.initialBearingDegrees(
            from: user.coordinate.ssGeoCoordinate,
            to: SSGeoCoordinate(latitude: entity.latitude, longitude: entity.longitude)
        )
        XCTAssertEqual(
            entity.bearingToClosestLocation(from: user, useEntranceIfAvailable: false),
            expectedBearing,
            accuracy: 0.01
        )
    }
}
