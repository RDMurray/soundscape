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
import SSDataContracts

@objcMembers class GeocodedAddress: NSObject {
    
    // MARK: Properties
    
    let name: String
    let location: CLLocation
    let addressLine: String
    let streetName: String
    let subThoroughfare: String?
    
    // MARK: Initialization
    
    init(name: String, location: CLLocation, addressLine: String, streetName: String, subThoroughfare: String?) {
        self.name = name
        self.location = location
        self.addressLine = addressLine
        self.streetName = streetName
        self.subThoroughfare = subThoroughfare
    }

    var estimatedAddressReadData: SSDataContracts.EstimatedAddressReadData {
        SSDataContracts.EstimatedAddressReadData(addressLine: addressLine,
                                 streetName: streetName,
                                 subThoroughfare: subThoroughfare)
    }
}
