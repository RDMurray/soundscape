//
//  Address.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation
import RealmSwift
import SSDataContracts

public class Address: Object {
    
    // MARK: Realm Properties
    
    @objc public dynamic var key: String = UUID().uuidString
    @objc public dynamic var lastSelectedDate: Date?
    @objc public dynamic var name: String = ""
    @objc public dynamic var addressLine: String?
    @objc public dynamic var streetName: String?
    @objc dynamic var latitude: CLLocationDegrees = 0.0
    @objc dynamic var longitude: CLLocationDegrees = 0.0
    @objc public dynamic var centroidLatitude: CLLocationDegrees = 0.0
    @objc public dynamic var centroidLongitude: CLLocationDegrees = 0.0
    @objc dynamic var searchString: String?
    
    // MARK: Initialization
    
    convenience init(geocodedAddress: GeocodedAddress, searchString: String? = nil) {
        self.init()
        
        name = geocodedAddress.name
        addressLine = geocodedAddress.addressLine
        streetName = geocodedAddress.streetName
        latitude = geocodedAddress.location.coordinate.latitude
        longitude = geocodedAddress.location.coordinate.longitude
        centroidLatitude = geocodedAddress.location.coordinate.latitude
        centroidLongitude = geocodedAddress.location.coordinate.longitude
        self.searchString = searchString
    }

    public var addressCacheRecord: AddressCacheRecord {
        AddressCacheRecord(
            key: key,
            lastSelectedDate: lastSelectedDate,
            name: name,
            addressLine: addressLine,
            streetName: streetName,
            latitude: latitude,
            longitude: longitude,
            centroidLatitude: centroidLatitude,
            centroidLongitude: centroidLongitude,
            searchString: searchString
        )
    }
    
    // MARK: Realm
    
    /// Indicates which property represents the primary key of this object
    public override static func primaryKey() -> String {
        return "key"
    }
    
}
