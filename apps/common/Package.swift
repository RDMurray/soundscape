// swift-tools-version: 6.0
// Copyright (c) Soundscape Community Contributers.

import PackageDescription

let package = Package(
    name: "SoundscapeCommon",
    defaultLocalization: "en-US",
    platforms: [
        .iOS(.v15),
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "SSDataStructures",
            targets: ["SSDataStructures"]
        ),
        .library(
            name: "SSGeo",
            targets: ["SSGeo"]
        ),
        .library(
            name: "SSLanguage",
            targets: ["SSLanguage"]
        ),
        .library(
            name: "SSDataDomain",
            targets: ["SSDataDomain"]
        ),
        .library(
            name: "SSDataContracts",
            targets: ["SSDataContracts"]
        ),
        .library(
            name: "SSGRDB",
            targets: ["SSGRDB"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.10.0"),
    ],
    targets: [
        .target(
            name: "SSDataStructures"
        ),
        .target(
            name: "SSGeo"
        ),
        .target(
            name: "SSLanguage",
            dependencies: ["SSGeo"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "SSDataDomain",
            dependencies: ["SSDataStructures", "SSGeo"]
        ),
        .target(
            name: "SSDataContracts",
            dependencies: ["SSDataDomain", "SSGeo"]
        ),
        .target(
            name: "SSGRDB",
            dependencies: [
                .product(name: "GRDB", package: "GRDB.swift"),
                "SSDataContracts",
                "SSDataDomain",
                "SSGeo",
            ]
        ),
        .testTarget(
            name: "SSDataStructuresTests",
            dependencies: ["SSDataStructures"]
        ),
        .testTarget(
            name: "SSGeoTests",
            dependencies: ["SSGeo"]
        ),
        .testTarget(
            name: "SSLanguageTests",
            dependencies: ["SSLanguage"]
        ),
        .testTarget(
            name: "SSDataDomainTests",
            dependencies: ["SSDataDomain"]
        ),
        .testTarget(
            name: "SSDataContractsTests",
            dependencies: ["SSDataContracts"]
        ),
        .testTarget(
            name: "SSGRDBTests",
            dependencies: ["SSGRDB"]
        ),
    ]
)
