//
//  UniversalLinkHandler.swift
//  Soundscape
//
//  Copyright (c) Microsoft Corporation.
//  Licensed under the MIT License.
//

import Foundation
import SSDataContracts

protocol UniversalLinkHandler {
    func handleUniversalLink(with queryItems: [URLQueryItem]?, version: UniversalLinkVersion)
}
