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
    dependencies: [
        .package(url: "https://github.com/apple/swift-testing.git", from: "0.9.0")
    ],
    targets: [
        .executableTarget(
            name: "DOpus"
        ),
        .testTarget(
            name: "DOpusTests",
            dependencies: [
                "DOpus",
                .product(name: "Testing", package: "swift-testing")
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
