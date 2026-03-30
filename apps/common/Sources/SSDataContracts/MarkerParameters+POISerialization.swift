// Copyright (c) Soundscape Community Contributers.

import Foundation
import SSDataDomain

public protocol EntityParameterRepresentablePOI {
    var entityParametersForSerialization: EntityParameters? { get }
}

public extension MarkerParameters {
    @MainActor
    init?(entity: POI,
          markerId: String?,
          estimatedAddress: String?,
          nickname: String?,
          annotation: String?,
          lastUpdatedDate: Date?) {
        let centroidCoordinate = entity.centroidSSGeoCoordinate
        let coordinate = CoordinateParameters(latitude: centroidCoordinate.latitude,
                                             longitude: centroidCoordinate.longitude)
        let entityParameters = (entity as? EntityParameterRepresentablePOI)?.entityParametersForSerialization
        let address = entityParameters == nil ? nil : entity.addressLine
        let location = LocationParameters(name: entity.localizedName,
                                          address: address,
                                          coordinate: coordinate,
                                          entity: entityParameters)

        self.init(id: markerId.flatMap { $0.isEmpty ? nil : $0 },
                  nickname: nickname.flatMap { $0.isEmpty ? nil : $0 },
                  annotation: annotation.flatMap { $0.isEmpty ? nil : $0 },
                  estimatedAddress: estimatedAddress.flatMap { $0.isEmpty ? nil : $0 },
                  lastUpdatedDate: lastUpdatedDate,
                  location: location)
    }
}
