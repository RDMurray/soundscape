// swift-tools-version: 6.0
// Copyright (c) Soundscape Community Contributers.

import PackageDescription

let package = Package(
    name: "SoundscapeIOS",
    platforms: [
        .iOS(.v17),
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "SoundscapeIOSData",
            targets: ["SoundscapeIOSData"]
        ),
    ],
    dependencies: [
        .package(path: "../common"),
    ],
    targets: [
        .target(
            name: "SoundscapeIOSData",
            dependencies: [
                .product(name: "SSDataContracts", package: "common"),
                .product(name: "SSDataDomain", package: "common"),
                .product(name: "SSGeo", package: "common"),
            ]
        ),
        .testTarget(
            name: "SoundscapeIOSDataTests",
            dependencies: ["SoundscapeIOSData"]
        ),
    ]
)
