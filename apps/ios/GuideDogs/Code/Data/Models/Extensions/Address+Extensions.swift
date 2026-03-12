//
//  Address+Extensions.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import SSLanguage
import SoundscapeIOSRealm

extension Address {
    @MainActor
    static func addressContainsStreet(address: String, streetName: String) -> Bool {
        let addressNorm = LanguageFormatter.expandCodedDirection(for: address).lowercasedWithAppLocale()
        let streetNameNorm = PostalAbbreviations.format(streetName, locale: LocalizationContext.currentAppLocale).lowercasedWithAppLocale()

        return addressNorm.contains(streetNameNorm)
    }
}
