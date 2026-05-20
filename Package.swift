// swift-tools-version: 6.3
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "DOpus",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "DOpus", targets: ["DOpus"])
    ],
    targets: [
        .executableTarget(
            name: "DOpus"
        ),
        .testTarget(
            name: "DOpusTests",
            dependencies: ["DOpus"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
