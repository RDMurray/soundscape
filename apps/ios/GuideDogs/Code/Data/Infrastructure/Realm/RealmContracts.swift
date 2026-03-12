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

public enum OSMTileCacheLookup {}

public enum SortStyle: String {
    case alphanumeric
    case distance
}
