// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "KinetiDesk",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "KinetiDesk", targets: ["KinetiDesk"])
    ],
    targets: [
        .executableTarget(
            name: "KinetiDesk",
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
