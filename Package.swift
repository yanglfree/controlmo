// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ControlMo",
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        .executableTarget(
            name: "ControlMo",
            path: "Sources/ControlMo",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreDisplay"),
            ]
        ),
    ]
)
