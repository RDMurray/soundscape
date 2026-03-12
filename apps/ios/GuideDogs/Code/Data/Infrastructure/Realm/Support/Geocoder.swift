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

public enum RealmBackendSupportRuntime {
    public struct Integration {
        public var currentLocale: () -> Locale
        public var localizedString: (String, [CVarArg]) -> String
        public var localizedStringExists: (String) -> Bool
        public var lowercasedWithCurrentLocale: (String) -> String
        public var isNetworkConnectionAvailable: () -> Bool
        public var trackAppleGeocoderRateLimitExceeded: () -> Void
        public var logAppInfo: (String) -> Void
        public var logAppError: (String) -> Void
        public var logSpatialDataError: (String) -> Void
        public var logIntersectionInfo: (String) -> Void
        public var logIntersectionWarning: (String) -> Void
        public var logIntersectionError: (String) -> Void

        public init(currentLocale: @escaping () -> Locale,
                    localizedString: @escaping (String, [CVarArg]) -> String,
                    localizedStringExists: @escaping (String) -> Bool,
                    lowercasedWithCurrentLocale: @escaping (String) -> String,
                    isNetworkConnectionAvailable: @escaping () -> Bool,
                    trackAppleGeocoderRateLimitExceeded: @escaping () -> Void,
                    logAppInfo: @escaping (String) -> Void,
                    logAppError: @escaping (String) -> Void,
                    logSpatialDataError: @escaping (String) -> Void,
                    logIntersectionInfo: @escaping (String) -> Void,
                    logIntersectionWarning: @escaping (String) -> Void,
                    logIntersectionError: @escaping (String) -> Void) {
            self.currentLocale = currentLocale
            self.localizedString = localizedString
            self.localizedStringExists = localizedStringExists
            self.lowercasedWithCurrentLocale = lowercasedWithCurrentLocale
            self.isNetworkConnectionAvailable = isNetworkConnectionAvailable
            self.trackAppleGeocoderRateLimitExceeded = trackAppleGeocoderRateLimitExceeded
            self.logAppInfo = logAppInfo
            self.logAppError = logAppError
            self.logSpatialDataError = logSpatialDataError
            self.logIntersectionInfo = logIntersectionInfo
            self.logIntersectionWarning = logIntersectionWarning
            self.logIntersectionError = logIntersectionError
        }

        static func disabled() -> Self {
            Self(
                currentLocale: { .current },
                localizedString: { key, _ in key },
                localizedStringExists: { _ in false },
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
    }

    private final class Storage: @unchecked Sendable {
        let lock = NSLock()
        var integration = Integration.disabled()
    }

    private static let storage = Storage()

    static func configure(with integration: Integration) {
        storage.lock.lock()
        storage.integration = integration
        storage.lock.unlock()
    }

    static func resetForTesting() {
        storage.lock.lock()
        storage.integration = .disabled()
        storage.lock.unlock()
    }

    private static func withIntegration<T>(_ body: (Integration) -> T) -> T {
        storage.lock.lock()
        let integration = storage.integration
        storage.lock.unlock()
        return body(integration)
    }

    static func currentLocale() -> Locale {
        withIntegration { $0.currentLocale() }
    }

    static func localizedString(_ key: String, _ arguments: CVarArg...) -> String {
        withIntegration { $0.localizedString(key, arguments) }
    }

    static func localizedStringExists(_ key: String) -> Bool {
        withIntegration { $0.localizedStringExists(key) }
    }

    static func lowercasedWithCurrentLocale(_ string: String) -> String {
        withIntegration { $0.lowercasedWithCurrentLocale(string) }
    }

    static func isNetworkConnectionAvailable() -> Bool {
        withIntegration { $0.isNetworkConnectionAvailable() }
    }

    static func trackAppleGeocoderRateLimitExceeded() {
        withIntegration { $0.trackAppleGeocoderRateLimitExceeded() }
    }

    static func logAppInfo(_ message: String) {
        withIntegration { $0.logAppInfo(message) }
    }

    static func logAppError(_ message: String) {
        withIntegration { $0.logAppError(message) }
    }

    static func logSpatialDataError(_ message: String) {
        withIntegration { $0.logSpatialDataError(message) }
    }

    static func logIntersectionInfo(_ message: String) {
        withIntegration { $0.logIntersectionInfo(message) }
    }

    static func logIntersectionWarning(_ message: String) {
        withIntegration { $0.logIntersectionWarning(message) }
    }

    static func logIntersectionError(_ message: String) {
        withIntegration { $0.logIntersectionError(message) }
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
        
        let timeoutTask: Task<Void, Never>? = Task { [weak self] in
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
