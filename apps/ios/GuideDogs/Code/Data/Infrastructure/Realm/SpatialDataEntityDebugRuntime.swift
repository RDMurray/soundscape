// Copyright (c) Soundscape Community Contributers.

import CoreLocation
import Foundation

@MainActor
enum SpatialDataEntityDebugRuntime {
    @MainActor
    struct Integration {
        var currentUserLocation: () -> CLLocation?

        static let unconfigured = Self(
            currentUserLocation: {
                SpatialDataEntityDebugRuntime.debugAssertUnconfigured(#function)
                return nil
            }
        )
    }

    private static var integration = Integration.unconfigured

    static func configure(with integration: Integration) {
        self.integration = integration
    }

    static func resetForTesting() {
        integration = .unconfigured
    }

    static func currentUserLocation() -> CLLocation? {
        integration.currentUserLocation()
    }

    nonisolated private static func debugAssertUnconfigured(_ method: StaticString) {
#if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            assertionFailure("SpatialDataEntityDebugRuntime is unconfigured when calling \(method)")
        }
#endif
    }
}
