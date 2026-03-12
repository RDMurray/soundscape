// Copyright (c) Soundscape Community Contributers.

import SSDataDomain

extension SecondaryRoadsContext {
    var localizedSecondaryRoadNames: [String] {
        secondaryRoadTypes.map { RealmBackendSupportRuntime.localizedString("osm.tag.\($0)") }
    }
}
