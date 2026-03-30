//
//  RouteCell.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Copyright (c) Soundscape Community Contributers.
//  Licensed under the MIT License.
//

import SwiftUI
import Combine
import SSDataDomain

@MainActor
class RouteModel: ObservableObject {
    let id: String
    
    @Published private(set) var isNew: Bool = false
    @Published private(set) var isActive: Bool = false
    @Published private(set) var name: String = ""
    @Published private(set) var description: String?
    
    private var tokens: [AnyCancellable] = []
    private var updateTask: Task<Void, Never>?
    
    init(id: String) {
        self.id = id
        
        tokens.append(NotificationCenter.default.publisher(for: .routeUpdated).sink { [weak self] notification in
            guard id == notification.userInfo?[Route.Keys.id] as? String else {
                return
            }
            
            self?.update()
        })
        
        update()
    }

    init(
        previewID: String = UUID().uuidString,
        isNew: Bool,
        isActive: Bool,
        name: String,
        description: String?
    ) {
        self.id = previewID
        self.isNew = isNew
        self.isActive = isActive
        self.name = name
        self.description = description
    }
    
    deinit {
        tokens.cancelAndRemoveAll()
        updateTask?.cancel()
    }
    
    private func update() {
        updateTask?.cancel()
        updateTask = Task { @MainActor [weak self] in
            guard let self else {
                return
            }

            guard let route = await AppContext.shared.dataServices.routes.route(byID: id) else {
                return
            }

            guard !Task.isCancelled else {
                return
            }

            let isActiveRoute: Bool
            if let routeGuidance = AppContext.shared.eventProcessor.activeBehavior as? RouteGuidance,
               case let .database(activeID) = routeGuidance.content.source {
                isActiveRoute = activeID == route.id
            } else {
                isActiveRoute = false
            }

            isNew = route.isNew
            isActive = isActiveRoute
            name = route.name
            description = route.routeDescription
        }
    }
}

struct RouteCell: View {
    
    @ScaledMetric(relativeTo: .body) private var badgeSize: CGFloat = 12.0
    
    @ObservedObject var model: RouteModel
    
    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            if model.isNew {
                Image(systemName: "circle.fill")
                    .resizable()
                    .frame(width: badgeSize, height: badgeSize)
                    .foregroundColor(.tertiaryForeground)
                    .padding([.top, .leading, .bottom], 20.0)
                    .accessibilityHidden(true)
            } else if model.isActive {
                AnimatedBeaconIcon(color: Color.yellowHighlight)
                    .frame(width: badgeSize, height: badgeSize)
                    .padding([.top, .leading, .bottom], 20.0)
                    .accessibilityLabel(GDLocalizedTextView("behavior.experience.badges.active"))
            }
            
            // text section
            VStack(alignment: .leading) {
                Text(model.name)
                    .locationNameTextFormat()
                    .accessibilityLabel(Text(model.isNew
                                             ? GDLocalizedString("markers.new_badge.acc_label", model.name)
                                             : model.name))
                
                if let desc = model.description {
                    Text(desc)
                        .locationDistanceTextFormat()
                }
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

struct RouteCell_Previews: PreviewProvider {
    static var previews: some View {
        return Group {
            RouteCell(
                model: RouteModel(
                    isNew: true,
                    isActive: false,
                    name: "Seattle Sightseeing Tour",
                    description: "A short walk through South Lake Union"
                )
            )
            RouteCell(
                model: RouteModel(
                    isNew: false,
                    isActive: true,
                    name: "Home To Store",
                    description: "Current active route"
                )
            )
        }
    }
}
