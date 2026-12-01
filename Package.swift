// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Imogen",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "ImogenCore",
            targets: ["ImogenCore"]
        ),
        .executable(
            name: "ImogenApp",
            targets: ["ImogenApp"]
        )
    ],
    targets: [
        .target(
            name: "ImogenCore",
            path: "Sources/ImogenCore"
        ),
        .executableTarget(
            name: "ImogenApp",
            dependencies: ["ImogenCore"],
            path: "Sources/ImogenApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("GameController"),
                .linkedFramework("CoreHaptics")
            ]
        ),
        .testTarget(
            name: "ImogenCoreTests",
            dependencies: ["ImogenCore"],
            path: "Tests/ImogenCoreTests"
        )
    ]
)
