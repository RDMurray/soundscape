//
//  MarkerCell.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import SwiftUI
import Combine
import CoreLocation
import SSLanguage
import SoundscapeIOSData
import struct SSDataDomain.ReferenceEntity

@MainActor
class MarkerModel: ObservableObject {
    let id: String
    
    private var location: CLLocation?
    
    @Published private(set) var isNew: Bool = false
    @Published private(set) var name: String = ""
    @Published private(set) var address: String = ""
    @Published private(set) var distance: String = ""
    @Published private(set) var distanceAccessibilityLabel: String = ""
    
    private var tokens: [AnyCancellable] = []
    private var updateTask: Task<Void, Never>?
    
    init(id: String) {
        self.id = id
        
        // Save initial value
        self.location = UIRuntimeProviderRegistry.providers.uiCurrentUserLocation()
        
        tokens.append(NotificationCenter.default.publisher(for: .markerUpdated).sink { [weak self] notification in
            guard id == notification.userInfo?[ReferenceEntity.Keys.entityId] as? String else {
                return
            }
            
            self?.update()
        })
        
        update()
    }

    init(
        previewID: String = UUID().uuidString,
        isNew: Bool,
        name: String,
        address: String,
        distance: String,
        distanceAccessibilityLabel: String
    ) {
        self.id = previewID
        self.location = nil
        self.isNew = isNew
        self.name = name
        self.address = address
        self.distance = distance
        self.distanceAccessibilityLabel = distanceAccessibilityLabel
    }
    
    deinit {
        tokens.cancelAndRemoveAll()
        updateTask?.cancel()
    }
    
    private func update() {
        updateTask?.cancel()
        updateTask = Task { @MainActor in
            guard let detail = await LocationDetail.load(markerId: id),
                  let poi = detail.entity else {
                return
            }

            guard !Task.isCancelled else {
                return
            }

            isNew = detail.isNew
            name = detail.displayName
            address = detail.displayAddress

            // Initialize `distance` and `direction` to an invalid value.
            var distance = -1.0
            var direction = -1.0

            if let userLocation = location {
                distance = poi.distanceToClosestLocation(from: userLocation)
                direction = poi.bearingToClosestLocation(from: userLocation)
            }

            if distance > 0, direction.isValid {
                let cardinalDirection = CardinalDirection(direction: direction)!

                // "30 m・NW"
                self.distance = LanguageFormatter.string(from: distance, abbreviated: true) + "・" + cardinalDirection.localizedAbbreviatedString
                // "30 meters・North West"
                distanceAccessibilityLabel = LanguageFormatter.spellOutDistance(distance) + cardinalDirection.localizedString
            } else if distance >= 0 {
                // "30 m"
                self.distance = LanguageFormatter.string(from: distance, abbreviated: true)
                // "30 meters"
                distanceAccessibilityLabel = LanguageFormatter.spellOutDistance(distance)
            } else if direction.isValid {
                let cardinalDirection = CardinalDirection(direction: direction)!

                // "NW"
                self.distance = cardinalDirection.localizedAbbreviatedString
                // "North West"
                distanceAccessibilityLabel = cardinalDirection.localizedString
            }
        }
    }
}

struct MarkerCell: View {
    
    @ScaledMetric(relativeTo: .body) private var badgeSize: CGFloat = 12.0
    @ObservedObject var model: MarkerModel
    
    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            if model.isNew {
                // icon
                Image(systemName: "circle.fill")
                    .resizable()
                    .frame(width: badgeSize, height: badgeSize)
                    .foregroundColor(.tertiaryForeground)
                    .padding([.top, .leading, .bottom], 20.0)
                    .accessibilityHidden(true)
            }
            
            // text section
            VStack(alignment: .leading) {
                Text(model.name)
                    .locationNameTextFormat()
                    .accessibilityLabel(Text(model.isNew
                                             ? GDLocalizedString("markers.new_badge.acc_label", model.name)
                                             : model.name))
                
                Text(model.distance)
                    .accessibilityLabel(Text(model.distanceAccessibilityLabel))
                    .locationDistanceTextFormat()
                
                Text(model.address)
                    .locationAddressTextFormat()
            }
            .locationCellTextPadding()
            
            Spacer()
            
            // accessory view
            Image(systemName: "chevron.right")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: badgeSize, height: badgeSize)
                .foregroundColor(.tertiaryForeground)
                .padding([.trailing])
                .accessibilityHidden(true)
        }
        .background(Color.primaryBackground)
        .accessibilityElement(children: .combine)
    }
}

struct MarkerCell_Previews: PreviewProvider {
    static var previews: some View {
        return Group {
            MarkerCell(
                model: MarkerModel(
                    isNew: true,
                    name: "Republic",
                    address: "429 Westlake Ave N, Seattle, WA 98109",
                    distance: "30 m・NW",
                    distanceAccessibilityLabel: "30 meters northwest"
                )
            )
            MarkerCell(
                model: MarkerModel(
                    isNew: false,
                    name: "Space Needle",
                    address: "400 Broad St, Seattle, WA 98109",
                    distance: "1.2 km",
                    distanceAccessibilityLabel: "1.2 kilometers"
                )
            )
        }
    }
}
