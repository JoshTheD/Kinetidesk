// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "DriftWall",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "DriftWall", targets: ["DriftWall"])
    ],
    targets: [
        .executableTarget(
            name: "DriftWall",
            path: "Sources/DriftWall",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("WebKit"),
                .linkedFramework("ImageIO"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreImage"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("IOKit")
            ]
        )
    ]
)
