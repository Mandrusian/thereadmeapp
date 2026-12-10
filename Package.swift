// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Readme",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Readme", path: "Sources/Readme", swiftSettings: [.swiftLanguageMode(.v5)])
    ]
)
