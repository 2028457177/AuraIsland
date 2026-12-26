// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "AuraIsland",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "AuraIsland",
            targets: ["AuraIsland"]
        )
    ],
    targets: [
        .executableTarget(
            name: "AuraIsland",
            path: "Sources/DynamicIsland",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("IOKit"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("CoreAudio")
            ]
        )
    ]
)
