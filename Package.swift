// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Racoon",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(name: "RacoonCore", targets: ["RacoonCore"]),
        .executable(name: "RacoonApp", targets: ["RacoonApp"])
    ],
    targets: [
        .target(
            name: "CMultitouchShim",
            path: "Sources/CMultitouchShim",
            publicHeadersPath: "include"
        ),
        .target(
            name: "RacoonCore",
            dependencies: ["CMultitouchShim"],
            path: "Sources/RacoonCore"
        ),
        .executableTarget(
            name: "RacoonApp",
            dependencies: ["RacoonCore"],
            path: "Sources/RacoonApp",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "RacoonCoreTests",
            dependencies: ["RacoonCore", "CMultitouchShim"],
            path: "Tests/RacoonCoreTests"
        )
    ]
)
