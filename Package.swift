// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "AIBar",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(
            name: "AIBar",
            path: "Sources/AIBar",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("WebKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
            ]
        )
    ],
    swiftLanguageModes: [.v5]
)
