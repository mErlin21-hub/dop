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
        .executable(name: "DOpus", targets: ["DOpus"])
    ],
    targets: [
        // Single executable that includes both the cross-platform Core layer
        // (Sources/DOpusCore/) and the macOS-specific layer (Sources/DOpusMacOS/).
        // The directory split is architectural; a hard module boundary with
        // package-level access will be added when a second platform target is built.
        .executableTarget(
            name: "DOpus",
            path: "Sources",
            sources: ["DOpusCore", "DOpusMacOS"]
        ),
        .testTarget(
            name: "DOpusTests",
            dependencies: ["DOpus"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
