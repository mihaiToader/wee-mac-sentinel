// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "WeeMacSentinel",
    platforms: [.macOS(.v14)],
    targets: [
        // UI-free logic (secret hashing, storage, matching), unit tested.
        .target(name: "SentinelCore"),
        // The menu bar app itself.
        .executableTarget(
            name: "WeeMacSentinel",
            dependencies: ["SentinelCore"]
        ),
        .testTarget(
            name: "SentinelCoreTests",
            dependencies: ["SentinelCore"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
