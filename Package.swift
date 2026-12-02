// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Lucentra",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "LucentraCore",
            targets: ["LucentraCore"]
        ),
        .executable(
            name: "Lucentra",
            targets: ["Lucentra"]
        )
    ],
    targets: [
        .target(
            name: "LucentraCore",
            path: "Sources/LucentraCore"
        ),
        .executableTarget(
            name: "Lucentra",
            dependencies: ["LucentraCore"],
            path: "Sources/Lucentra"
        ),
        .testTarget(
            name: "LucentraCoreTests",
            dependencies: ["LucentraCore"],
            path: "Tests/LucentraCoreTests"
        )
    ]
)
