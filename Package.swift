// swift-tools-version:5.9
// Lets the platform-independent layout code be tested with `swift test`, without Xcode or a simulator.
import PackageDescription

let package = Package(
    name: "BorderCore",
    targets: [
        .target(name: "BorderCore", path: "PhotoBorder/Core"),
        .testTarget(name: "BorderCoreTests", dependencies: ["BorderCore"], path: "Tests/BorderCoreTests"),
    ]
)
