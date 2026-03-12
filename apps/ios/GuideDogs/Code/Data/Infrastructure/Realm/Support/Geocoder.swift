//
//  Geocoder.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import Foundation
import CoreLocation
import Contacts

enum RealmBackendSupportRuntime {
    struct Integration {
        var currentLocale: () -> Locale
        var localizedString: (String, [CVarArg]) -> String
        var lowercasedWithCurrentLocale: (String) -> String
        var isNetworkConnectionAvailable: () -> Bool
        var trackAppleGeocoderRateLimitExceeded: () -> Void
        var logAppInfo: (String) -> Void
        var logAppError: (String) -> Void
        var logSpatialDataError: (String) -> Void
        var logIntersectionInfo: (String) -> Void
        var logIntersectionWarning: (String) -> Void
        var logIntersectionError: (String) -> Void

        static let disabled = Self(
            currentLocale: { .current },
            localizedString: { key, _ in key },
            lowercasedWithCurrentLocale: { $0.lowercased(with: .current) },
            isNetworkConnectionAvailable: { true },
            trackAppleGeocoderRateLimitExceeded: {},
            logAppInfo: { _ in },
            logAppError: { _ in },
            logSpatialDataError: { _ in },
            logIntersectionInfo: { _ in },
            logIntersectionWarning: { _ in },
            logIntersectionError: { _ in }
        )
    }

    private static var integration = Integration.disabled

    static func configure(with integration: Integration) {
        self.integration = integration
    }

    static func resetForTesting() {
        integration = .disabled
    }

    static func currentLocale() -> Locale {
        integration.currentLocale()
    }

    static func localizedString(_ key: String, _ arguments: CVarArg...) -> String {
        integration.localizedString(key, arguments)
    }

    static func lowercasedWithCurrentLocale(_ string: String) -> String {
        integration.lowercasedWithCurrentLocale(string)
    }

    static func isNetworkConnectionAvailable() -> Bool {
        integration.isNetworkConnectionAvailable()
    }

    static func trackAppleGeocoderRateLimitExceeded() {
        integration.trackAppleGeocoderRateLimitExceeded()
    }

    static func logAppInfo(_ message: String) {
        integration.logAppInfo(message)
    }

    static func logAppError(_ message: String) {
        integration.logAppError(message)
    }

    static func logSpatialDataError(_ message: String) {
        integration.logSpatialDataError(message)
    }

    static func logIntersectionInfo(_ message: String) {
        integration.logIntersectionInfo(message)
    }

    static func logIntersectionWarning(_ message: String) {
        integration.logIntersectionWarning(message)
    }

    static func logIntersectionError(_ message: String) {
        integration.logIntersectionError(message)
    }
}

@MainActor
class Geocoder {
    
    // MARK: Properties
    
    private let geocoder: AddressGeocoderProtocol
    private let addressFormatter = AddressFormatter()
    
    // MARK: Initialization
    
    init(geocoder: AddressGeocoderProtocol) {
        self.geocoder = geocoder
    }
    
    private func processPlacemarks(_ placemarks: [CLPlacemark]) -> [GeocodedAddress] {
        var geocodedComponents: [GeocodedAddress] = []
        
        for placemark in placemarks {
            guard let placemarkLocation = placemark.location else { continue }
            guard let placemarkAddress = addressFormatter.format(from: placemark, country: false) else { continue }
            let formattedPlacemarkAddress = placemarkAddress.replacingOccurrences(of: "\n", with: ", ")
            
            let placemarkStreet = placemark.street ?? placemark.subLocality ?? placemark.state ?? placemark.subAdministrativeArea ?? placemark.state ?? ""
            
            let component = GeocodedAddress(name: placemark.name ?? placemarkStreet,
                                            location: placemarkLocation,
                                            addressLine: formattedPlacemarkAddress,
                                            streetName: placemarkStreet,
                                            subThoroughfare: placemark.subThoroughfare)
            geocodedComponents.append(component)
        }
        
        return geocodedComponents
    }
    
    // MARK: Forward Geocoding Methods
    
    func geocodeAddressString(address: String, in region: CLRegion? = nil, completionHandler: @escaping ([GeocodedAddress]?) -> Void) {
        // If we cannot call the geocoding service or the geocoding fails, return nil
        // else, return an array or results
        
        guard RealmBackendSupportRuntime.isNetworkConnectionAvailable() else {
            // Always call completion handler
            completionHandler(nil)
            return
        }

        // Call geocoding service
        // When input region is `nil` and location services are enabled,
        // the geocoder will use the user's location to pick the best results
        geocoder.geocodeAddressString(address, in: region, preferredLocale: RealmBackendSupportRuntime.currentLocale(), completionHandler: { [weak self] (results, error) in
            guard error == nil else {
                completionHandler(nil)
                return
            }
            
            guard let results = results else {
                completionHandler(nil)
                return
            }
            
            completionHandler(self?.processPlacemarks(results))
        })
    }
    
    // MARK: Reverse Geocoding Methods
    
    func geocodeLocation(location: CLLocation, completionHandler: @escaping ([GeocodedAddress]?) -> Void) {
        // If we cannot call the geocoding service or the geocoding fails, return nil
        // else, return an array or results
        
        guard RealmBackendSupportRuntime.isNetworkConnectionAvailable() else {
            // Always call completion handler
            completionHandler(nil)
            return
        }
        
        var timeoutTask: Task<Void, Never>? = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard let self = self, !Task.isCancelled else { return }
            self.geocoder.cancelGeocode()
            completionHandler(nil)
        }
        
        // Call geocoding service
        // When input region is `nil` and location services are enabled,
        // the geocoder will use the user's location to pick the best results
        geocoder.reverseGeocodeLocation(location, preferredLocale: RealmBackendSupportRuntime.currentLocale(), completionHandler: { [weak self] (results, error) in
            timeoutTask?.cancel()
            
            guard error == nil else {
                if let error = error as? CLError, error.code == CLError.Code.network {
                    RealmBackendSupportRuntime.trackAppleGeocoderRateLimitExceeded()
                    RealmBackendSupportRuntime.logAppError("Apple Geocoder rate limit exceeded")
                }
                
                completionHandler(nil)
                return
            }
            
            guard let results = results else {
                completionHandler(nil)
                return
            }
            
            completionHandler(self?.processPlacemarks(results))
        })
    }
}
