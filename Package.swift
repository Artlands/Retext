// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Retext",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "Retext",
            targets: ["Retext"]
        )
    ],
    targets: [
        .executableTarget(
            name: "Retext",
            path: "Sources/Retext",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(name: "RetextTests", dependencies: ["Retext"])
    ]
)
