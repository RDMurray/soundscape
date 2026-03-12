// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSData

public typealias MarkerParameters = SSDataContracts.MarkerParameters
public typealias RouteParameters = SSDataContracts.RouteParameters
public typealias RouteWaypointParameters = SSDataContracts.RouteWaypointParameters
public typealias SpatialIntersectionRegion = SSDataContracts.SpatialIntersectionRegion
public typealias RouteReadMetadata = SSDataContracts.RouteReadMetadata
public typealias ReferenceReadMetadata = SSDataContracts.ReferenceReadMetadata
public typealias ReferenceCalloutReadData = SSDataContracts.ReferenceCalloutReadData
public typealias EstimatedAddressReadData = SSDataContracts.EstimatedAddressReadData
public typealias AddressCacheRecord = SSDataContracts.AddressCacheRecord

@MainActor
public protocol RouteReadContract: SSDataContracts.SpatialRouteReadContract,
                                   SSDataContracts.SpatialRouteParametersReadContract
where RouteParametersValue == RouteParameters,
      RouteParametersContextValue == RouteParameters.Context {}

@MainActor
public protocol ReferenceReadContract: SSDataContracts.SpatialReferenceReadContract,
                                       SSDataContracts.SpatialReferenceMarkerReadContract,
                                       SSDataContracts.SpatialPointOfInterestReadContract
where MarkerParametersValue == MarkerParameters,
      PointOfInterestValue == POI,
      GenericLocationValue == GenericLocation {}

@MainActor
public protocol TileReadContract: SSDataContracts.SpatialTileReadContract
where Tile == VectorTile,
      NearbyLocation == POI {}

@MainActor
public protocol SpatialReadContract: SSDataContracts.SpatialReadContract,
                                     RouteReadContract,
                                     ReferenceReadContract,
                                     TileReadContract
where RouteParametersValue == RouteParameters,
      RouteParametersContextValue == RouteParameters.Context,
      MarkerParametersValue == MarkerParameters,
      PointOfInterestValue == POI,
      GenericLocationValue == GenericLocation,
      Tile == VectorTile,
      NearbyLocation == POI {}

@MainActor
public protocol SpatialWriteContract: SSDataContracts.SpatialWriteContract,
                                      SSDataContracts.SpatialRouteWriteContract,
                                      SSDataContracts.SpatialReferenceWriteContract
where GenericLocationValue == GenericLocation {}

@MainActor
public protocol SpatialMaintenanceWriteContract: SSDataContracts.SpatialMaintenanceWriteContract,
                                                 SSDataContracts.SpatialRouteMaintenanceWriteContract,
                                                 SSDataContracts.SpatialAddressMaintenanceWriteContract,
                                                 SSDataContracts.SpatialReferenceMaintenanceWriteContract
where MarkerParametersValue == MarkerParameters,
      PointOfInterestValue == POI {}

protocol EntityParameterRepresentablePOI: POI {
    var entityParametersForSerialization: EntityParameters? { get }
}

public enum OSMTileCacheLookup {}

public enum SortStyle: String {
    case alphanumeric
    case distance
}

@MainActor
extension MarkerParameters {
    init?(entity: POI,
          markerId: String?,
          estimatedAddress: String?,
          nickname: String?,
          annotation: String?,
          lastUpdatedDate: Date?) {
        let coordinate = CoordinateParameters(latitude: entity.centroidLatitude, longitude: entity.centroidLongitude)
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

    init?(marker: ReferenceEntity) {
        self.init(entity: marker.getPOI(),
                  markerId: marker.id,
                  estimatedAddress: marker.estimatedAddress,
                  nickname: marker.nickname,
                  annotation: marker.annotation,
                  lastUpdatedDate: marker.lastUpdatedDate)
    }

    init?(markerId: String, using spatialRead: any ReferenceReadContract) async {
        guard let marker = await spatialRead.referenceEntity(byID: markerId) else {
            return nil
        }

        let locationMarker = await spatialRead.referenceEntity(byCoordinate: marker.coordinate)
        let resolvedMarker = locationMarker ?? marker

        self.init(entity: resolvedMarker.getPOI(),
                  markerId: markerId,
                  estimatedAddress: resolvedMarker.estimatedAddress,
                  nickname: resolvedMarker.nickname,
                  annotation: resolvedMarker.annotation,
                  lastUpdatedDate: resolvedMarker.lastUpdatedDate)
    }
}

@MainActor
extension RouteParameters {
    init?(route: Route, context: Context, using spatialRead: any ReferenceReadContract) async {
        let id = route.id
        let name = route.name
        let routeDescription = route.routeDescription
        var waypoints: [RouteWaypointParameters] = []
        waypoints.reserveCapacity(route.waypoints.count)

        for waypoint in route.waypoints {
            let marker = await MarkerParameters(markerId: waypoint.markerId, using: spatialRead)
            waypoints.append(RouteWaypointParameters(index: waypoint.index, markerId: waypoint.markerId, marker: marker))
        }

        let createdDate = context == .backup ? route.createdDate : nil
        let lastUpdatedDate = context == .backup ? route.lastUpdatedDate : nil
        let lastSelectedDate = context == .backup ? route.lastSelectedDate : nil

        guard context == .backup || waypoints.contains(where: { $0.marker == nil }) == false else {
            return nil
        }

        self.init(id: id,
                  name: name,
                  routeDescription: routeDescription,
                  waypoints: waypoints,
                  createdDate: createdDate,
                  lastUpdatedDate: lastUpdatedDate,
                  lastSelectedDate: lastSelectedDate)
    }
}

@MainActor
extension Route {
    var firstWaypointLocation: CLLocation? {
        guard let latitude = firstWaypointLatitude, let longitude = firstWaypointLongitude else {
            return nil
        }

        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        guard coordinate.isValidLocationCoordinate else {
            return nil
        }

        return CLLocation(coordinate)
    }

    init(name: String, description: String?, waypoints: [RouteWaypoint], firstWaypointCoordinate: CLLocationCoordinate2D?) {
        self.init(name: name,
                  routeDescription: description,
                  waypoints: waypoints)

        if let resolvedFirstWaypointCoordinate = firstWaypointCoordinate ?? Self.firstWaypointCoordinate(for: waypoints) {
            firstWaypointLatitude = resolvedFirstWaypointCoordinate.latitude
            firstWaypointLongitude = resolvedFirstWaypointCoordinate.longitude
        }
    }
}
