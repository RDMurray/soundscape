// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation
import SSDataContracts
import SSDataDomain
import SSGeo
import SoundscapeIOSData

@MainActor
public protocol ReferenceReadContract: SSDataContracts.SpatialReferenceReadContract,
                                       SSDataContracts.SpatialReferenceMarkerReadContract,
                                       SSDataContracts.SpatialPointOfInterestReadContract
where MarkerParametersValue == MarkerParameters,
      PointOfInterestValue == POI,
      GenericLocationValue == GenericLocation {}

@MainActor
public protocol SpatialReadContract: SSDataContracts.SpatialReadContract,
                                     ReferenceReadContract,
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

enum OSMTileCacheLookup {}

public enum SortStyle: String {
    case alphanumeric
    case distance
}
