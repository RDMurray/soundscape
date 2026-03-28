// Copyright (c) Soundscape Community Contributers.

import Foundation
import SSDataDomain
import SSGeo
import Testing

@testable import SSDataContracts

private struct SerializablePointOfInterestStub: POI, EntityParameterRepresentablePOI {
    let key: String
    let name: String
    let localizedName: String
    let superCategory: String
    let addressLine: String?
    let centroidCoordinate: SSGeoCoordinate
    let entityParametersForSerialization: EntityParameters?

    func contains(location: SSGeoCoordinate) -> Bool {
        centroidCoordinate == location
    }

    func closestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> SSGeoLocation {
        SSGeoLocation(coordinate: centroidCoordinate)
    }

    func distanceToClosestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> Double {
        0
    }

    func bearingToClosestLocation(from location: SSGeoLocation, useEntranceIfAvailable: Bool) -> Double {
        0
    }
}

struct SSDataContractsTests {
    @Test
    func addressCacheRecordPreservesValues() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let record = AddressCacheRecord(key: "address-1",
                                        lastSelectedDate: now,
                                        name: "Home",
                                        estimatedAddress: EstimatedAddressReadData(addressLine: "123 Main St",
                                                                                   streetName: "Main St",
                                                                                   subThoroughfare: "123"),
                                        coordinate: SSGeoCoordinate(latitude: 47.62, longitude: -122.34),
                                        centroidCoordinate: SSGeoCoordinate(latitude: 47.62, longitude: -122.34),
                                        searchString: "home")

        #expect(record.key == "address-1")
        #expect(record.lastSelectedDate == now)
        #expect(record.name == "Home")
        #expect(record.estimatedAddress?.addressLine == "123 Main St")
        #expect(record.estimatedAddress?.streetName == "Main St")
        #expect(record.coordinate.latitude == 47.62)
        #expect(record.coordinate.longitude == -122.34)
    }

    @Test
    func metadataAndCalloutTypesPreserveFields() {
        let routeMetadata = RouteReadMetadata(id: "route-1", lastUpdatedDate: nil)
        let referenceMetadata = ReferenceReadMetadata(id: "marker-1", lastUpdatedDate: nil)
        let callout = ReferenceCalloutReadData(name: "Marker", superCategory: "places")
        let estimatedAddress = EstimatedAddressReadData(addressLine: "123 Main St",
                                                        streetName: "Main St",
                                                        subThoroughfare: "123")

        #expect(routeMetadata.id == "route-1")
        #expect(referenceMetadata.id == "marker-1")
        #expect(callout.name == "Marker")
        #expect(callout.superCategory == "places")
        #expect(estimatedAddress.addressLine == "123 Main St")
        #expect(estimatedAddress.streetName == "Main St")
        #expect(estimatedAddress.subThoroughfare == "123")
    }

    @Test
    func intersectionRegionStoresCenterAndSpan() {
        let region = SpatialIntersectionRegion(center: .init(latitude: 47.6205, longitude: -122.3493),
                                               latitudeDelta: 0.01,
                                               longitudeDelta: 0.02)

        #expect(region.center.latitude == 47.6205)
        #expect(region.center.longitude == -122.3493)
        #expect(region.latitudeDelta == 0.01)
        #expect(region.longitudeDelta == 0.02)
    }

    @MainActor
    @Test
    func markerParametersSerializationIncludesEntityPayloadWhenPOIProvidesIt() {
        let updatedDate = Date(timeIntervalSince1970: 1_700_000_000)
        let entity = SerializablePointOfInterestStub(
            key: "poi-1",
            name: "Cafe",
            localizedName: "Localized Cafe",
            superCategory: "food",
            addressLine: "123 Main St",
            centroidCoordinate: SSGeoCoordinate(latitude: 47.6205, longitude: -122.3493),
            entityParametersForSerialization: EntityParameters(source: .osm, lookupInformation: "poi-1")
        )

        let parameters = MarkerParameters(entity: entity,
                                          markerId: "marker-1",
                                          estimatedAddress: "Near Main St",
                                          nickname: "Favorite",
                                          annotation: "Front door",
                                          lastUpdatedDate: updatedDate)

        #expect(parameters?.id == "marker-1")
        #expect(parameters?.location.name == "Localized Cafe")
        #expect(parameters?.location.address == "123 Main St")
        #expect(parameters?.location.entity?.lookupInformation == "poi-1")
        #expect(parameters?.lastUpdatedDate == updatedDate)
    }

    @Test
    func geoJSONGeometryParserExtractsTypeAndCoordinates() {
        let point = GeoJSONGeometryParser.coordinates(geoJson: """
        {
            "type": "Point",
            "coordinates": [100.0, 0.0]
        }
        """)
        let line = GeoJSONGeometryParser.coordinates(geoJson: """
        {
            "type": "LineString",
            "coordinates": [
                [100.0, 0.0],
                [101.0, 1.0]
            ]
        }
        """)

        #expect(point.type == .point)
        #expect((point.points as? GAPoint) == [100.0, 0.0])
        #expect(line.type == .lineString)
        #expect((line.points as? GALine) == [[100.0, 0.0], [101.0, 1.0]])
    }

    @Test
    func geoJSONGeometryParserCalculatesCentroidForPolygonData() {
        let centroid = GeoJSONGeometryParser.centroid(geoJson: """
        {
            "type": "Polygon",
            "coordinates": [
                [
                    [100.0, 0.0],
                    [101.0, 0.0],
                    [101.0, 1.0],
                    [100.0, 1.0],
                    [100.0, 0.0]
                ]
            ]
        }
        """)

        #expect(centroid != nil)
        if let centroid {
            #expect(centroid.longitude == 100.5)
            #expect(centroid.latitude == 0.5)
        }
    }
}
