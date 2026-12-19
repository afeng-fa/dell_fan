// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DellFansController",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "DellFansController", targets: ["DellFansController"]),
        .library(name: "DellFanCore", targets: ["DellFanCore"])
    ],
    targets: [
        .target(
            name: "DellFanCore",
            path: "Sources/DellFanCore"
        ),
        .executableTarget(
            name: "DellFansController",
            dependencies: ["DellFanCore"],
            path: "Sources/DellFansController"
        ),
        .testTarget(
            name: "DellFanCoreTests",
            dependencies: ["DellFanCore"],
            path: "Tests/DellFanCoreTests"
        )
    ]
)
