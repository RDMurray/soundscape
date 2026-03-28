// swift-tools-version: 6.0
// Copyright (c) Soundscape Community Contributers.

import PackageDescription

let package = Package(
    name: "SoundscapeIOS",
    platforms: [
        .iOS(.v15),
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "SoundscapeIOSData",
            targets: ["SoundscapeIOSData"]
        ),
        .library(
            name: "SoundscapeIOSRealm",
            targets: ["SoundscapeIOSRealm"]
        ),
    ],
    dependencies: [
        .package(path: "../common"),
        .package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.10.0"),
        .package(url: "https://github.com/realm/realm-cocoa", exact: "10.11.0"),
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
        .target(
            name: "SoundscapeIOSRealm",
            dependencies: [
                .product(name: "GRDB", package: "GRDB.swift"),
                .product(name: "SSGRDB", package: "common"),
                "SoundscapeIOSData",
                .product(name: "RealmSwift", package: "realm-cocoa"),
                .product(name: "SSDataContracts", package: "common"),
                .product(name: "SSDataDomain", package: "common"),
                .product(name: "SSGeo", package: "common"),
                .product(name: "SSLanguage", package: "common"),
            ],
            path: "GuideDogs/Code/Data/Infrastructure/Realm",
            exclude: [
                "DataContractRegistry+RealmDefaults.swift",
                "Samplable.swift",
                "SpatialDataContext.swift",
            ],
            swiftSettings: [
                .unsafeFlags(["-Xfrontend", "-warn-concurrency"]),
            ]
        ),
        .testTarget(
            name: "SoundscapeIOSDataTests",
            dependencies: ["SoundscapeIOSData"]
        ),
        .testTarget(
            name: "SoundscapeIOSRealmTests",
            dependencies: ["SoundscapeIOSRealm"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
