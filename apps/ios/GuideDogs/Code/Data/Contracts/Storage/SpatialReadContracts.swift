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
typealias SpatialIntersectionRegion = SSDataContracts.SpatialIntersectionRegion
typealias RouteReadMetadata = SSDataContracts.RouteReadMetadata
typealias ReferenceReadMetadata = SSDataContracts.ReferenceReadMetadata
typealias ReferenceCalloutReadData = SSDataContracts.ReferenceCalloutReadData
typealias EstimatedAddressReadData = SSDataContracts.EstimatedAddressReadData
typealias AddressCacheRecord = SSDataContracts.AddressCacheRecord

typealias ReferenceReadContract = SoundscapeIOSRealm.ReferenceReadContract
typealias SpatialReadContract = SoundscapeIOSRealm.SpatialReadContract
typealias SpatialWriteContract = SoundscapeIOSRealm.SpatialWriteContract
typealias SpatialMaintenanceWriteContract = SoundscapeIOSRealm.SpatialMaintenanceWriteContract
typealias SpatialDataContract = SoundscapeIOSRealm.SpatialDataContract
#else
typealias SpatialIntersectionRegion = SSDataContracts.SpatialIntersectionRegion
typealias RouteReadMetadata = SSDataContracts.RouteReadMetadata
typealias ReferenceReadMetadata = SSDataContracts.ReferenceReadMetadata
typealias ReferenceCalloutReadData = SSDataContracts.ReferenceCalloutReadData
typealias EstimatedAddressReadData = SSDataContracts.EstimatedAddressReadData
typealias AddressCacheRecord = SSDataContracts.AddressCacheRecord

@MainActor
protocol ReferenceReadContract: SpatialReferenceReadContract,
                                SpatialReferenceMarkerReadContract,
                                SpatialPointOfInterestReadContract
where MarkerParametersValue == MarkerParameters,
      PointOfInterestValue == POI,
      GenericLocationValue == GenericLocation {}

@MainActor
protocol SpatialReadContract: SSDataContracts.SpatialReadContract,
                              ReferenceReadContract,
                              SpatialRouteReadContract,
                              SpatialRouteParametersReadContract,
                              SpatialTileReadContract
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

@MainActor
protocol SpatialDataContract: SSDataContracts.SpatialDataContract,
                              SpatialReadContract,
                              SpatialWriteContract,
                              SpatialMaintenanceWriteContract {}
#endif
