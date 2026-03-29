//
//  RealmReferenceEntity.swift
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
import SSDataDomain
import SSGeo

extension ReferenceEntity {
    @MainActor
    init(realmEntity: RealmReferenceEntity) {
        self.init(id: realmEntity.id,
                  entityKey: realmEntity.entityKey,
                  lastUpdatedDate: realmEntity.lastUpdatedDate,
                  lastSelectedDate: realmEntity.lastSelectedDate,
                  isNew: realmEntity.isNew,
                  isTemp: realmEntity.isTemp,
                  coordinate: realmEntity.geoCoordinate,
                  nickname: realmEntity.nickname,
                  estimatedAddress: realmEntity.estimatedAddress,
                  annotation: realmEntity.annotation)
    }
}

enum ReferenceEntityError: Error {
    case entityDoesNotExist
    case cannotAddMarker
}

extension Notification.Name {
    static let markerAdded = Notification.Name("GDAMarkerAdded")
    static let markerRemoved = Notification.Name("GDAMarkerRemoved")
    static let markerUpdated = Notification.Name("GDAMarkerUpdated")
}

@MainActor
class RealmReferenceEntity: Object, ObjectKeyIdentifiable {
    // MARK: Constants
    
    struct Keys {
        static let entityId = ReferenceEntity.Keys.entityId
    }
    
    // MARK: Properties

    @Persisted(primaryKey: true) var id: String = UUID().uuidString // Primary key
    @Persisted var entityKey: String?
    @Persisted var lastUpdatedDate: Date?
    @Persisted var lastSelectedDate: Date? = Date()
    @Persisted var isNew: Bool = true
    @Persisted var isTemp: Bool = true
    
    @Persisted var latitude: CLLocationDegrees = 0.0
    @Persisted var longitude: CLLocationDegrees = 0.0
    
    @Persisted var nickname: String?
    @Persisted var estimatedAddress: String?
    @Persisted var annotation: String?
    
    private lazy var _poi: POI? = {
        guard let key = entityKey else {
            return nil
        }

        return GRDBSpatialCacheMaintenanceService().resolvedPointOfInterest(byKey: key)
    }()
    
    // MARK: Computed Properties
    
    /// CLLocationCoordinate2D for the referenced entity
    var coordinate: CLLocationCoordinate2D {
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Portable coordinate payload for cross-platform boundaries.
    var geoCoordinate: SSGeoCoordinate {
        coordinate.ssGeoCoordinate
    }
    
    /// A computed property that returns the "preferred" name of the POI. If the entity
    /// has a nickname, that will be returned, otherwise the given name of the entity
    /// will be returned
    var name: String {
        domainEntity.preferredName(resolvedPointOfInterest: _poi)
    }
    
    /// The "given" name of an entity is the name attached to the underlying POI object
    var givenLocalizedName: String {
        domainEntity.localizedName(resolvedPointOfInterest: _poi)
    }
    
    /// The address of an entity returns the known address of the underlying POI if
    /// it exists, or the estimated address of the reference otherwise.
    var address: String {
        domainEntity.formattedAddress(
            resolvedPointOfInterest: _poi,
            nearName: { RealmBackendSupportRuntime.localizedString("directions.near_name", $0) },
            unknownAddress: RealmBackendSupportRuntime.localizedString("directions.unknown_address")
        )
    }
    
    /// Address string that should be used when displaying this reference entity on screen
    var displayAddress: String {
        domainEntity.formattedDisplayAddress(
            resolvedPointOfInterest: _poi,
            nearName: { RealmBackendSupportRuntime.localizedString("directions.near_name", $0) },
            unknownAddress: RealmBackendSupportRuntime.localizedString("directions.unknown_address"),
            isResolvedPointOfInterestAddress: _poi?.isAddress ?? false
        )
    }
    
    // MARK: Initialization
    
    /// Reference Entity initializer.
    ///
    /// - Parameters:
    ///   - entityKey: Primary key of the backing POI for this reference entity
    ///   - coordinate: The lat/lon of the reference entity. This parameter is used for re-caching the backing POI information if the cached data is deleted but the reference entity is not.
    ///   - name: Optional nickname for the reference entity
    convenience init(coordinate: CLLocationCoordinate2D, entityKey: String? = nil, name: String? = nil, estimatedAddress: String? = nil, annotation: String? = nil, temp: Bool = false) {
        self.init()
        
        // Set entity
        self.entityKey = entityKey
        
        // Set location info for re-caching
        latitude = coordinate.latitude
        longitude = coordinate.longitude
        
        // Set the nickname
        if let name = name, name.isEmpty == false {
            nickname = name
        } else {
            nickname = nil
        }
        
        // Set the estimated address from the generic location
        if let estimatedAddress = estimatedAddress, estimatedAddress.isEmpty == false {
            self.estimatedAddress = estimatedAddress
        } else {
            self.estimatedAddress = nil
        }
        
        // Set the annotation
        if let annotation = annotation, annotation.isEmpty == false {
            self.annotation = annotation
        } else {
            self.annotation = nil
        }
        
        // Set temporary status
        isTemp = temp
    }

    convenience init(coordinate: SSGeoCoordinate, entityKey: String? = nil, name: String? = nil, estimatedAddress: String? = nil, annotation: String? = nil, temp: Bool = false) {
        self.init(
            coordinate: coordinate.clCoordinate,
            entityKey: entityKey,
            name: name,
            estimatedAddress: estimatedAddress,
            annotation: annotation,
            temp: temp
        )
    }
    
    convenience init(location: GenericLocation, name: String? = nil, estimatedAddress: String? = nil, annotation: String? = nil, temp: Bool = false) {
        self.init()
        
        // Set location info for re-caching
        latitude = location.latitude
        longitude = location.longitude
        
        // Set the nickname
        if let name = name, name.isEmpty == false {
            nickname = name
        } else {
            nickname = nil
        }
        
        // Set the estimated address from the generic location
        if let estimatedAddress = estimatedAddress, estimatedAddress.isEmpty == false {
            self.estimatedAddress = estimatedAddress
        } else {
            self.estimatedAddress = nil
        }
        
        if let annotation = annotation, annotation.isEmpty == false {
            self.annotation = annotation
        } else {
            self.annotation = nil
        }
        
        // Set temporary status
        isTemp = temp
    }
    
    convenience init?(markerParameters: MarkerParameters, entity: POI) {
        guard let id = markerParameters.id else { return nil }
        
        self.init()

        self.id = id
        if entity is GenericLocation {
            self.entityKey = nil
        } else {
            self.entityKey = entity.key
        }
        self.isNew = true
        self.isTemp = false
        
        self.latitude = markerParameters.location.coordinate.latitude
        self.longitude = markerParameters.location.coordinate.longitude
        
        if let nickname = markerParameters.nickname, nickname.isEmpty == false {
            self.nickname = nickname
        } else {
            self.nickname = nil
        }
        
        if let estimatedAddress = markerParameters.estimatedAddress, estimatedAddress.isEmpty == false {
            self.estimatedAddress = estimatedAddress
        } else {
            self.estimatedAddress = nil
        }
        
        if let annotation = markerParameters.annotation, annotation.isEmpty == false {
            self.annotation = annotation
        } else {
            self.annotation = nil
        }
    }
    
    // MARK: Methods
    
    /// Helper method for calculating the distance from this RealmReferenceEntity to
    /// another coordinate.
    ///
    /// - Parameter from: The other location
    /// - Returns: Distance to the other location
    func distanceToClosestLocation(from location: CLLocation) -> CLLocationDistance {
        domainEntity.distanceToClosestLocation(from: location, resolvedPointOfInterest: _poi)
    }
    
    /// Bearing from the entity to the user's location
    ///
    /// - Parameter to: The user's location
    /// - Returns: Bearing from the entity to the user's location
    func bearingToClosestLocation(from location: CLLocation) -> CLLocationDirection {
        domainEntity.bearingToClosestLocation(from: location, resolvedPointOfInterest: _poi)
    }
    
    /// Helper method for calculating the closest location on the underlying POI for this
    /// RealmReferenceEntity. Uses entrances on the entity if any exist.
    ///
    /// - Parameter location: The user's location
    /// - Returns: Closest location on the RealmReferenceEntity
    func closestLocation(from location: CLLocation) -> CLLocation {
        domainEntity.closestLocation(from: location, resolvedPointOfInterest: _poi)
    }
    
    /// Gets the POI for the reference entity.
    ///
    /// - Returns: A POI referenced by this RealmReferenceEntity
    func getPOI() -> POI {
        domainEntity.pointOfInterest(resolvedPointOfInterest: _poi)
    }
    
}

extension RealmReferenceEntity {
    @MainActor
    var domainEntity: ReferenceEntity {
        ReferenceEntity(realmEntity: self)
    }
}
