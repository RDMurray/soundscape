//
//  RealmReferenceQueryService.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import CoreLocation
import Foundation
import SSDataDomain

@MainActor
struct RealmReferenceQueryService {
    func referenceEntities() -> [RealmReferenceEntity] {
        referenceEntities(isTemp: false)
    }

    func referenceEntities(isTemp: Bool = false) -> [RealmReferenceEntity] {
        referenceEntities(with: NSPredicate(format: "isTemp = %@", NSNumber(value: isTemp)))
    }

    func referenceEntity(byID id: String) -> RealmReferenceEntity? {
        autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                return nil
            }

            return database.object(ofType: RealmReferenceEntity.self, forPrimaryKey: id)
        }
    }

    func referenceEntity(byEntityKey key: String) -> RealmReferenceEntity? {
        referenceEntities(with: NSPredicate(format: "entityKey = %@", key)).first
            ?? referenceEntity(byID: key)
    }

    func referenceEntity(byLocation coordinate: CLLocationCoordinate2D, isTemp: Bool? = false) -> RealmReferenceEntity? {
        referenceEntities(near: coordinate, range: 1.0, isTemp: isTemp).first
    }

    func referenceEntity(byGenericLocation location: GenericLocation, isTemp: Bool? = false) -> RealmReferenceEntity? {
        referenceEntity(
            byLocation: CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude),
            isTemp: isTemp
        )
    }

    func referenceEntities(
        near coordinate: CLLocationCoordinate2D,
        range: CLLocationDistance,
        isTemp: Bool? = false
    ) -> [RealmReferenceEntity] {
        let distancePredicate = NSPredicate(
            centerCoordinate: coordinate,
            span: range * 2,
            latitudeKey: "latitude",
            longitudeKey: "longitude"
        )

        let predicate: NSPredicate
        if let isTemp {
            predicate = NSCompoundPredicate(
                andPredicateWithSubpredicates: [
                    distancePredicate,
                    NSPredicate(format: "isTemp = %@", NSNumber(value: isTemp)),
                ]
            )
        } else {
            predicate = distancePredicate
        }

        return referenceEntities(with: predicate)
    }

    func markersNear(_ coordinate: CLLocationCoordinate2D, range: CLLocationDistance) -> [ReferenceEntity] {
        referenceEntities(near: coordinate, range: range).map(\.domainEntity)
    }

    func genericLocations(near location: CLLocation, range: CLLocationDistance?) -> [POI] {
        let predicate = NSPredicate(
            centerCoordinate: location.coordinate,
            span: (range ?? SpatialDataDefaults.cacheDistance) * 2,
            latitudeKey: "latitude",
            longitudeKey: "longitude"
        )
        let entityPredicate = NSPredicate(format: "entityKey == nil AND isTemp == false")
        let predicates = NSCompoundPredicate(andPredicateWithSubpredicates: [entityPredicate, predicate])

        return referenceEntities(with: predicates).map { $0.getPOI() }
    }

    func referenceEntities(with predicate: NSPredicate) -> [RealmReferenceEntity] {
        autoreleasepool {
            guard let database = try? RealmHelper.getDatabaseRealm() else {
                return []
            }

            return Array(database.objects(RealmReferenceEntity.self).filter(predicate))
        }
    }
}
