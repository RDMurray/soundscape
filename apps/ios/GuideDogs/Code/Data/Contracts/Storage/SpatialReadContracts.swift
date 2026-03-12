//
//  SpatialReadContracts.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community Contributers.
//

import Foundation
import SSDataContracts
import SSGeo
import SoundscapeIOSData
#if canImport(SoundscapeIOSRealm)
import SoundscapeIOSRealm
#endif

#if canImport(SoundscapeIOSRealm)
typealias SpatialIntersectionRegion = SoundscapeIOSRealm.SpatialIntersectionRegion
typealias RouteReadMetadata = SoundscapeIOSRealm.RouteReadMetadata
typealias ReferenceReadMetadata = SoundscapeIOSRealm.ReferenceReadMetadata
typealias ReferenceCalloutReadData = SoundscapeIOSRealm.ReferenceCalloutReadData
typealias EstimatedAddressReadData = SoundscapeIOSRealm.EstimatedAddressReadData
typealias AddressCacheRecord = SoundscapeIOSRealm.AddressCacheRecord

typealias RouteReadContract = SoundscapeIOSRealm.RouteReadContract
typealias ReferenceReadContract = SoundscapeIOSRealm.ReferenceReadContract
typealias TileReadContract = SoundscapeIOSRealm.TileReadContract
typealias SpatialReadContract = SoundscapeIOSRealm.SpatialReadContract
typealias SpatialWriteContract = SoundscapeIOSRealm.SpatialWriteContract
typealias SpatialMaintenanceWriteContract = SoundscapeIOSRealm.SpatialMaintenanceWriteContract
#else
typealias SpatialIntersectionRegion = SSDataContracts.SpatialIntersectionRegion
typealias RouteReadMetadata = SSDataContracts.RouteReadMetadata
typealias ReferenceReadMetadata = SSDataContracts.ReferenceReadMetadata
typealias ReferenceCalloutReadData = SSDataContracts.ReferenceCalloutReadData
typealias EstimatedAddressReadData = SSDataContracts.EstimatedAddressReadData
typealias AddressCacheRecord = SSDataContracts.AddressCacheRecord

@MainActor
protocol RouteReadContract: SpatialRouteReadContract,
                            SpatialRouteParametersReadContract
where RouteParametersValue == RouteParameters,
      RouteParametersContextValue == RouteParameters.Context {}

@MainActor
protocol ReferenceReadContract: SpatialReferenceReadContract,
                                SpatialReferenceMarkerReadContract,
                                SpatialPointOfInterestReadContract
where MarkerParametersValue == MarkerParameters,
      PointOfInterestValue == POI,
      GenericLocationValue == GenericLocation {}

@MainActor
protocol TileReadContract: SpatialTileReadContract where Tile == VectorTile, NearbyLocation == POI {}

@MainActor
protocol SpatialReadContract: SSDataContracts.SpatialReadContract,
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
protocol SpatialWriteContract: SSDataContracts.SpatialWriteContract,
                               SpatialRouteWriteContract,
                               SpatialReferenceWriteContract
where GenericLocationValue == GenericLocation {}

@MainActor
protocol SpatialMaintenanceWriteContract: SSDataContracts.SpatialMaintenanceWriteContract,
                                          SpatialRouteMaintenanceWriteContract,
                                          SpatialAddressMaintenanceWriteContract,
                                          SpatialReferenceMaintenanceWriteContract
where MarkerParametersValue == MarkerParameters,
      PointOfInterestValue == POI {}
#endif
