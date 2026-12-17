// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PRWatcher",
    platforms: [.macOS(.v14)],
    targets: [
        // UI-free logic lives in its own target so it can be unit tested without an app bundle.
        .target(name: "PRWatcherCore"),
        .executableTarget(name: "PRWatcher", dependencies: ["PRWatcherCore"]),
        .testTarget(name: "PRWatcherCoreTests", dependencies: ["PRWatcherCore"]),
    ]
)
