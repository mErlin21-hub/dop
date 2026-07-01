// swift-tools-version: 6.3
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "DOpus",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
        .tvOS(.v17)
    ],
    products: [
        .executable(name: "DOpus",    targets: ["DOpusMacOS"]),
        .executable(name: "DOpusPad", targets: ["DOpusPad"]),
        .library(name: "DOpusCore",   targets: ["DOpusCore"])
    ],
    targets: [
        // Cross-platform domain layer — no AppKit/UIKit dependency.
        .target(
            name: "DOpusCore",
            path: "Sources/DOpusCore"
        ),
        // macOS application.
        .executableTarget(
            name: "DOpusMacOS",
            dependencies: ["DOpusCore"],
            path: "Sources/DOpusMacOS",
            exclude: ["DOpus.entitlements"]
        ),
        // iPadOS / iOS application.
        .executableTarget(
            name: "DOpusPad",
            dependencies: ["DOpusCore"],
            path: "Sources/DOpusPad",
            exclude: ["DOpusPad.entitlements", "Info.plist"]
        ),
        .testTarget(
            name: "DOpusTests",
            dependencies: ["DOpusCore"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
