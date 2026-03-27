// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import SSDataContracts
import SSDataDomain
import SSGeo

@MainActor
public protocol SpatialGraphReadContract {
    func road(byKey key: String) async -> Road?
    func roadType(forKey key: String) async -> String?
    func roadIsRoundabout(forKey key: String) async -> Bool
    func roadCoordinates(forKey key: String) async -> [SSGeoCoordinate]?
    func intersections(forRoadKey key: String) async -> [Intersection]
    func roads(forIntersectionKey key: String) async -> [Road]
    func tileSnapshots(around location: SSGeoLocation, radiusMeters: Double, zoomLevel: UInt) async -> [SpatialDataTileSnapshot]
}

@MainActor
public protocol SpatialReadContract: SSDataContracts.SpatialReadContract,
                                     SpatialGraphReadContract,
                                     SSDataContracts.SpatialReferenceReadContract,
                                     SSDataContracts.SpatialReferenceMarkerReadContract,
                                     SSDataContracts.SpatialPointOfInterestReadContract,
                                     SSDataContracts.SpatialRouteReadContract,
                                     SSDataContracts.SpatialRouteParametersReadContract,
                                     SSDataContracts.SpatialTileReadContract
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

@MainActor
public protocol SpatialDataContract: SSDataContracts.SpatialDataContract,
                                     SpatialReadContract,
                                     SpatialWriteContract,
                                     SpatialMaintenanceWriteContract {}
