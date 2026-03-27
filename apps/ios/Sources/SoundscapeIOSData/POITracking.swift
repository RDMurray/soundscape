// Copyright (c) Soundscape Community Contributers.

import Foundation

@MainActor
public protocol POITrackingMetadata {
    var isGenericTrackingPOI: Bool { get }
    var trackingIdentifier: String { get }
}

public extension POI {
    @MainActor
    var isGenericOSMPOI: Bool {
        (self as? any POITrackingMetadata)?.isGenericTrackingPOI ?? false
    }

    @MainActor
    var keyForTracking: String {
        (self as? any POITrackingMetadata)?.trackingIdentifier ?? key
    }
}
