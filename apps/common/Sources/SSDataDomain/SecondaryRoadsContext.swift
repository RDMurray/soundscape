// Copyright (c) Soundscape Community Contributers.

public enum SecondaryRoadsContext: Sendable {
    case standard
    case automotive
    case strict
}

public extension SecondaryRoadsContext {
    var secondaryRoadTypes: [String] {
        switch self {
        case .standard:
            return Self.standardSecondaryRoadTypes
        case .automotive:
            return Self.automotiveSecondaryRoadTypes
        case .strict:
            return Self.strictSecondaryRoadTypes
        }
    }

    private static let standardSecondaryRoadTypes = [
        "walking_path",
        "bicycle_path",
        "crossing",
        "steps",
        "merging_lane",
    ]

    private static let automotiveSecondaryRoadTypes = standardSecondaryRoadTypes + [
        "road",
        "service_road",
    ]

    private static let strictSecondaryRoadTypes = automotiveSecondaryRoadTypes + [
        "residential_street",
        "pedestrian_street",
    ]
}
