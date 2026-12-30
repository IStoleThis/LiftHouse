// swift-tools-version:5.9
// Core logic as a Swift package so it can be unit-tested on Linux (no Mac needed).
// The iOS app target compiles these same sources directly (see project.yml).
import PackageDescription

let package = Package(
    name: "LiftHouseCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "LiftHouseCore", targets: ["LiftHouseCore"])
    ],
    targets: [
        .target(
            name: "LiftHouseCore",
            path: "Sources/LiftHouseCore",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "LiftHouseCoreTests",
            dependencies: ["LiftHouseCore"],
            path: "Tests/LiftHouseCoreTests",
            resources: [.copy("Fixtures")]
        )
    ]
)
