//
//  LocationAccessibilityActionDelegate.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Licensed under the MIT License.
//

import Foundation
import SoundscapeIOSData

@MainActor
protocol LocationAccessibilityActionDelegate: AnyObject {
    func didSelectLocationAction(_ action: LocationAction, entity: POI)
}
