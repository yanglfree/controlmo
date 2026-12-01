// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ControlMo",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "ControlMo", targets: ["ControlMo"]),
        .library(name: "ControlMoCore", targets: ["ControlMoCore"]),
    ],
    targets: [
        .target(
            name: "ControlMoCore",
            path: "Sources/ControlMoCore",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreGraphics"),
            ]
        ),
        .executableTarget(
            name: "ControlMo",
            dependencies: ["ControlMoCore"],
            path: "Sources/ControlMo",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics"),
            ]
        ),
        .testTarget(
            name: "ControlMoCoreTests",
            dependencies: ["ControlMoCore"],
            path: "Tests/ControlMoCoreTests"
        ),
    ]
)
