// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MarkShot",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "MarkShotCore"),
        .executableTarget(name: "MarkShot", dependencies: ["MarkShotCore"]),
        .testTarget(name: "MarkShotCoreTests", dependencies: ["MarkShotCore"]),
    ],
    swiftLanguageModes: [.v5]
)
