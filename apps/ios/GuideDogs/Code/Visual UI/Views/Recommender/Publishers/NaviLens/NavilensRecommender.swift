//
//  NavilensRecommender.swift
//  Soundscape
//
//  Copyright (c) Soundscape Community.
//  Licensed under the MIT License.
//

import Foundation
import Combine
import SwiftUI
import CoreLocation
import struct SSDataDomain.Filter
import SSGeo
import SoundscapeIOSData

/*
 * This recommender listens for location updates and queries for nearby NaviLens-enabled POIs.
 * If there is such a POI nearby the given location, the recommender publishes a corresponding
 * `NavilensRecommenderView`, else the recommender publishes a `nil` value.
 *
 */
@MainActor
class NavilensRecommender: Recommender {
    
    // Properties
    
    let publisher: CurrentValueSubject<(() -> AnyView)?, Never> = .init(nil)
    private var listeners: [AnyCancellable] = []
    private var publishTask: Task<Void, Never>?
    
    // MARK: Initialization
    
    init() {
        self.publishCurrentValue()
        
        listeners.append(NotificationCenter.default.publisher(for: .locationUpdated)
                            // Other recommender throttles checks to every 15 seconds, but
                            // we want to know as soon as a relevant POI comes into range
                            .throttle(for: 3.0, scheduler: RunLoop.main, latest: true)
                            .receive(on: RunLoop.main)
                            .sink(receiveValue: { [weak self] _ in
                                guard let `self` = self else {
                                    return
                                }
                                
                                self.publishCurrentValue()
                            }))
    }
    
    deinit {
        publishTask?.cancel()
        listeners.cancelAndRemoveAll()
    }
    
    // MARK: Manage Publisher
    
    private func publishCurrentValue() {
        publishTask?.cancel()
        publishTask = Task { @MainActor [weak self] in
            guard let self else {
                return
            }

            let providers = UIRuntimeProviderRegistry.providers
            guard let location = providers.uiCurrentUserLocation() else {
                self.publisher.value = nil
                return
            }

            // Search for NaviLens-enabled POIs within 30 meters of given location.
            let navilensOnly = Filter.superCategories(orExpected: [SuperCategory.navilens])
            let navilensInRangeDistance: CLLocationDistance = 30

            guard let dataView = await providers.uiSpatialDataContext()?
                .getDataViewAsync(for: location, searchDistance: navilensInRangeDistance) else {
                guard !Task.isCancelled else {
                    return
                }
                self.publisher.value = nil
                return
            }

            guard !Task.isCancelled else {
                return
            }

            guard let first = dataView.pois.filtered(by: navilensOnly).sorted(by: {
                location.coordinate.ssGeoCoordinate.distance(to: $0.centroidCoordinate.ssGeoCoordinate)
                    < location.coordinate.ssGeoCoordinate.distance(to: $1.centroidCoordinate.ssGeoCoordinate)
            }).first else {
                self.publisher.value = nil
                return
            }

            let distance = location.coordinate.ssGeoCoordinate.distance(to: first.centroidCoordinate.ssGeoCoordinate)
            guard distance <= navilensInRangeDistance else {
                self.publisher.value = nil
                return
            }

            GDLogVerbose(.spatialData, String(format: "Nearest NaviLens POI is %fm away", distance))
            self.publisher.value = {
                AnyView(NavilensRecommenderView(poi: first))
            }
        }
    }
    
}
