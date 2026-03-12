//
//  GeocodedAddress.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation

@objcMembers public class GeocodedAddress: NSObject {
    
    // MARK: Properties
    
    public let name: String
    public let location: CLLocation
    public let addressLine: String
    public let streetName: String
    public let subThoroughfare: String?
    
    // MARK: Initialization
    
    public init(name: String, location: CLLocation, addressLine: String, streetName: String, subThoroughfare: String?) {
        self.name = name
        self.location = location
        self.addressLine = addressLine
        self.streetName = streetName
        self.subThoroughfare = subThoroughfare
    }
    
}
