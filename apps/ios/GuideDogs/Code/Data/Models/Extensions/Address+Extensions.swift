//
//  Address+Extensions.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation
import SSLanguage
import SoundscapeIOSRealm

private enum AddressCacheRecordField {
    static let latitude = "latitude"
    static let longitude = "longitude"
    static let searchString = "searchString"
}

extension Address {
    @MainActor
    static func addressContainsStreet(address: String, streetName: String) -> Bool {
        let addressNorm = LanguageFormatter.expandCodedDirection(for: address).lowercasedWithAppLocale()
        let streetNameNorm = PostalAbbreviations.format(streetName, locale: LocalizationContext.currentAppLocale).lowercasedWithAppLocale()

        return addressNorm.contains(streetNameNorm)
    }

    // Temporary app-owned bridge while cache reset still snapshots address Realm objects directly.
    var cacheRecord: AddressCacheRecord {
        AddressCacheRecord(
            key: key,
            lastSelectedDate: lastSelectedDate,
            name: name,
            addressLine: addressLine,
            streetName: streetName,
            latitude: value(forKey: AddressCacheRecordField.latitude) as? CLLocationDegrees ?? centroidLatitude,
            longitude: value(forKey: AddressCacheRecordField.longitude) as? CLLocationDegrees ?? centroidLongitude,
            centroidLatitude: centroidLatitude,
            centroidLongitude: centroidLongitude,
            searchString: value(forKey: AddressCacheRecordField.searchString) as? String
        )
    }
}
